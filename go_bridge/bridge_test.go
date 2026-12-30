package teleport_bridge

import (
	"bytes"
	"context"
	"crypto/ed25519"
	"crypto/rand"
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"
	"time"

	"golang.org/x/crypto/ssh"
)

func generateTestSSHSigner(t *testing.T) (ssh.Signer, ssh.PublicKey) {
	t.Helper()
	_, priv, err := ed25519.GenerateKey(rand.Reader)
	if err != nil {
		t.Fatalf("generate ed25519 key: %v", err)
	}
	signer, err := ssh.NewSignerFromKey(priv)
	if err != nil {
		t.Fatalf("new signer: %v", err)
	}
	return signer, signer.PublicKey()
}

func signHostCert(t *testing.T, ca ssh.Signer, hostPub ssh.PublicKey, principals []string, validBefore time.Time) *ssh.Certificate {
	t.Helper()
	cert := &ssh.Certificate{
		Key:             hostPub,
		CertType:        ssh.HostCert,
		KeyId:           "test-host",
		ValidPrincipals: principals,
		ValidAfter:      uint64(time.Now().Add(-time.Minute).Unix()),
		ValidBefore:     uint64(validBefore.Unix()),
	}
	if err := cert.SignCert(rand.Reader, ca); err != nil {
		t.Fatalf("sign host cert: %v", err)
	}
	return cert
}

func TestParseSSHHostKeysAndBuildHostKeyCallback(t *testing.T) {
	caSigner, caPub := generateTestSSHSigner(t)
	rogueCASigner, _ := generateTestSSHSigner(t)
	_, hostPub := generateTestSSHSigner(t)

	authKeyLine := ssh.MarshalAuthorizedKey(caPub)
	knownHostsLine := append([]byte("@cert-authority *.cluster.local "), authKeyLine...)

	keys := parseSSHHostKeys(
		knownHostsLine,
		authKeyLine, // duplicate should be deduplicated
		[]byte("# comment\n\n"),
	)
	if len(keys) != 1 {
		t.Fatalf("expected 1 deduplicated CA key, got %d", len(keys))
	}

	if _, err := buildHostKeyCallback(nil, "cluster.local"); err == nil {
		t.Fatalf("expected error when no host CAs are provided")
	}

	cb, err := buildHostKeyCallback(keys, "cluster.local")
	if err != nil {
		t.Fatalf("buildHostKeyCallback failed: %v", err)
	}

	// Valid host cert for exact short hostname.
	validCert := signHostCert(t, caSigner, hostPub, []string{"bastion-node"}, time.Now().Add(time.Hour))
	if err := cb("bastion-node:3022", nil, validCert); err != nil {
		t.Fatalf("expected valid host cert to pass, got: %v", err)
	}

	// Valid host cert with cluster-qualified principal when caller uses short hostname.
	fqdnCert := signHostCert(t, caSigner, hostPub, []string{"bastion-node.cluster.local"}, time.Now().Add(time.Hour))
	if err := cb("bastion-node:3022", nil, fqdnCert); err != nil {
		t.Fatalf("expected cluster-qualified host cert to pass, got: %v", err)
	}

	// Untrusted CA must be rejected.
	rogueCert := signHostCert(t, rogueCASigner, hostPub, []string{"bastion-node"}, time.Now().Add(time.Hour))
	if err := cb("bastion-node:3022", nil, rogueCert); err == nil {
		t.Fatalf("expected cert signed by untrusted CA to be rejected")
	}

	// Wrong principal must be rejected.
	wrongHostCert := signHostCert(t, caSigner, hostPub, []string{"other-node"}, time.Now().Add(time.Hour))
	if err := cb("bastion-node:3022", nil, wrongHostCert); err == nil {
		t.Fatalf("expected cert for wrong host to be rejected")
	}

	// Expired cert must be rejected.
	expiredCert := signHostCert(t, caSigner, hostPub, []string{"bastion-node"}, time.Now().Add(-time.Second))
	if err := cb("bastion-node:3022", nil, expiredCert); err == nil {
		t.Fatalf("expected expired host cert to be rejected")
	}

	// Raw non-certificate host key must be rejected.
	if err := cb("bastion-node:3022", nil, hostPub); err == nil {
		t.Fatalf("expected raw unsigned host key to be rejected")
	}
}

func TestReadLimitedBodyAndTruncateErrorBody(t *testing.T) {
	small, err := readLimitedBody(bytes.NewReader([]byte("hello")), 10)
	if err != nil || string(small) != "hello" {
		t.Fatalf("expected small body to succeed, got %q, err=%v", string(small), err)
	}

	if _, err := readLimitedBody(bytes.NewReader(bytes.Repeat([]byte("a"), 11)), 10); err == nil {
		t.Fatalf("expected oversized body to fail")
	}

	longErr := strings.Repeat("x", maxErrorBodyLength+50)
	truncated := truncateErrorBody([]byte("  " + longErr + "\n"))
	if len([]rune(truncated)) != maxErrorBodyLength+3 || !strings.HasSuffix(truncated, "...") {
		t.Fatalf("unexpected truncated error body length=%d", len([]rune(truncated)))
	}
}

func TestFetchClusterInfoWithClient(t *testing.T) {
	_, caPub := generateTestSSHSigner(t)
	hostCALine := "@cert-authority *.prod.local " + string(ssh.MarshalAuthorizedKey(caPub))

	srv := httptest.NewTLSServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		switch r.URL.RequestURI() {
		case "/webapi/ping":
			w.WriteHeader(http.StatusOK)
			_, _ = w.Write([]byte(`{"cluster_name":"prod.local"}`))
		case "/webapi/auth/export?type=tls":
			w.WriteHeader(http.StatusOK)
			_, _ = w.Write([]byte("-----BEGIN CERTIFICATE-----\nFAKE\n-----END CERTIFICATE-----\n"))
		case "/webapi/auth/export?type=host":
			w.WriteHeader(http.StatusOK)
			_, _ = w.Write([]byte(hostCALine))
		default:
			w.WriteHeader(http.StatusNotFound)
		}
	}))
	defer srv.Close()

	cluster, tlsCA, hostCA, err := fetchClusterInfoWithClient(context.Background(), srv.Client(), srv.URL)
	if err != nil {
		t.Fatalf("fetchClusterInfoWithClient failed: %v", err)
	}
	if cluster != "prod.local" {
		t.Fatalf("expected cluster prod.local, got %q", cluster)
	}
	if !strings.Contains(string(tlsCA), "BEGIN CERTIFICATE") {
		t.Fatalf("expected TLS CA PEM, got %q", string(tlsCA))
	}
	if len(parseSSHHostKeys(hostCA)) != 1 {
		t.Fatalf("expected 1 parsed SSH host CA key")
	}

	// Non-2xx status on /webapi/ping must fail.
	errSrv := httptest.NewTLSServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		w.WriteHeader(http.StatusBadGateway)
		_, _ = w.Write([]byte("<html>502 Bad Gateway</html>"))
	}))
	defer errSrv.Close()

	if _, _, _, err := fetchClusterInfoWithClient(context.Background(), errSrv.Client(), errSrv.URL); err == nil {
		t.Fatalf("expected error on 502 from /webapi/ping")
	}
}
