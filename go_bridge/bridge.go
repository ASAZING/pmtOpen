// Package teleport_bridge provides a gomobile-compatible Go bridge for OpenPSG
// on Android, supporting Teleport login (user + password + TOTP), database
// discovery, and local `--tunnel` TCP port forwarding for PostgreSQL and MySQL.
package teleport_bridge

import (
	"bytes"
	"context"
	"crypto/rand"
	"crypto/rsa"
	"crypto/tls"
	"crypto/x509"
	"encoding/json"
	"encoding/pem"
	"errors"
	"fmt"
	"io"
	"net"
	"net/http"
	"os"
	"path/filepath"
	"strings"
	"sync"
	"time"

	"github.com/gravitational/teleport/api/client"
	"github.com/gravitational/teleport/api/client/proto"
	"github.com/gravitational/teleport/api/client/proxy"
	tssh "github.com/gravitational/teleport/api/ssh"
	"github.com/gravitational/teleport/api/utils/sshutils"
	"golang.org/x/crypto/ssh"
)

const (
	maxHTTPBodyBytes   int64 = 2 << 20 // 2 MiB max response size from Teleport proxy
	maxErrorBodyLength       = 300     // Truncate server error bodies surfaced to UI
)

type sessionInfo struct {
	Proxy      string `json:"proxy"`
	Username   string `json:"username"`
	Cluster    string `json:"cluster"`
	ValidUntil string `json:"validUntil,omitempty"`
	Active     bool   `json:"active"`
}

type databaseInfo struct {
	Name        string            `json:"name"`
	Protocol    string            `json:"protocol"`
	URI         string            `json:"uri"`
	Description string            `json:"description"`
	Users       []string          `json:"users"`
	Names       []string          `json:"names"`
	Labels      map[string]string `json:"labels"`
}

type pingResponse struct {
	ClusterName string `json:"cluster_name"`
}

type authLoginReq struct {
	User      string        `json:"user"`
	Password  string        `json:"password"`
	TOTPCode  string        `json:"totp_code,omitempty"`
	SSHPubKey []byte        `json:"ssh_pub_key,omitempty"`
	TLSPubKey []byte        `json:"tls_pub_key,omitempty"`
	TTL       time.Duration `json:"ttl"`
}

type authLoginResp struct {
	Username    string `json:"username"`
	Cert        []byte `json:"cert"`
	TLSCert     []byte `json:"tls_cert"`
	HostSigners []struct {
		ClusterName      string   `json:"cluster_name"`
		DomainName       string   `json:"domain_name"`
		HostCertificates [][]byte `json:"host_certificates,omitempty"`
		Certs            [][]byte `json:"certs,omitempty"`
	} `json:"host_signers"`
}

type activeTunnel struct {
	listener net.Listener
	cancel   context.CancelFunc
}

var (
	mu           sync.Mutex
	homeDir      string
	apiClient    *client.Client
	proxyAddr    string
	clusterName  string
	username     string
	privKeyPEM   []byte
	tlsPubPEM    []byte
	sshSigner    ssh.Signer
	sshHostKeyCB ssh.HostKeyCallback
	userTLSCert  tls.Certificate
	caPool       *x509.CertPool
	caPEM        []byte
	tunnels      = make(map[int]*activeTunnel)
)

// Init configures the Teleport profile directory inside Android's internal storage.
func Init(appFilesDir string) {
	mu.Lock()
	defer mu.Unlock()
	homeDir = filepath.Join(appFilesDir, ".tsh")
	_ = os.MkdirAll(homeDir, 0o700)
	_ = os.Setenv("HOME", appFilesDir)
}

func normalizeProxyAddr(proxy string) string {
	p := strings.TrimSpace(proxy)
	p = strings.TrimPrefix(p, "https://")
	p = strings.TrimPrefix(p, "http://")
	p = strings.TrimSuffix(p, "/")
	if !strings.Contains(p, ":") {
		p = p + ":443"
	}
	return p
}

func generateKeyPair() (privPEM []byte, tlsPub []byte, sshPub []byte, err error) {
	key, err := rsa.GenerateKey(rand.Reader, 2048)
	if err != nil {
		return nil, nil, nil, err
	}
	privBytes := x509.MarshalPKCS1PrivateKey(key)
	privPEM = pem.EncodeToMemory(&pem.Block{Type: "RSA PRIVATE KEY", Bytes: privBytes})

	pubBytes, err := x509.MarshalPKIXPublicKey(&key.PublicKey)
	if err != nil {
		return nil, nil, nil, err
	}
	tlsPub = pem.EncodeToMemory(&pem.Block{Type: "PUBLIC KEY", Bytes: pubBytes})

	sPub, err := ssh.NewPublicKey(&key.PublicKey)
	if err != nil {
		return nil, nil, nil, err
	}
	sshPub = ssh.MarshalAuthorizedKey(sPub)
	return privPEM, tlsPub, sshPub, nil
}

func readLimitedBody(r io.Reader, limit int64) ([]byte, error) {
	data, err := io.ReadAll(io.LimitReader(r, limit+1))
	if err != nil {
		return nil, err
	}
	if int64(len(data)) > limit {
		return nil, fmt.Errorf("la respuesta HTTP excede el límite de %d bytes", limit)
	}
	return data, nil
}

func truncateErrorBody(body []byte) string {
	cleaned := strings.Join(strings.Fields(string(body)), " ")
	if cleaned == "" {
		return "sin detalle del servidor"
	}
	runes := []rune(cleaned)
	if len(runes) > maxErrorBodyLength {
		return string(runes[:maxErrorBodyLength]) + "..."
	}
	return cleaned
}

func parseSSHHostKeys(rawBlobs ...[]byte) []ssh.PublicKey {
	var keys []ssh.PublicKey
	addUnique := func(pub ssh.PublicKey) {
		if pub == nil {
			return
		}
		for _, existing := range keys {
			if sshutils.KeysEqual(existing, pub) {
				return
			}
		}
		keys = append(keys, pub)
	}

	for _, blob := range rawBlobs {
		if len(bytes.TrimSpace(blob)) == 0 {
			continue
		}
		for _, rawLine := range bytes.Split(blob, []byte("\n")) {
			line := bytes.TrimSpace(rawLine)
			if len(line) == 0 || bytes.HasPrefix(line, []byte("#")) {
				continue
			}
			if _, _, pub, _, _, err := ssh.ParseKnownHosts(line); err == nil {
				addUnique(pub)
				continue
			}
			if pub, _, _, _, err := ssh.ParseAuthorizedKey(line); err == nil {
				addUnique(pub)
			}
		}
	}
	return keys
}

func buildHostKeyCallback(hostCAs []ssh.PublicKey, cluster string) (ssh.HostKeyCallback, error) {
	if len(hostCAs) == 0 {
		return nil, errors.New("no se encontraron claves CA de host SSH de Teleport")
	}
	base, err := sshutils.NewHostKeyCallback(sshutils.HostKeyCallbackConfig{
		GetHostCheckers: func() ([]ssh.PublicKey, error) {
			return hostCAs, nil
		},
	})
	if err != nil {
		return nil, fmt.Errorf("error configurando verificación de host SSH: %w", err)
	}
	return func(addr string, remote net.Addr, key ssh.PublicKey) error {
		err := base(addr, remote, key)
		if err == nil || cluster == "" {
			return err
		}
		// Teleport node certs may list "<node>.<cluster>" when the user enters a short node name.
		host, port, splitErr := net.SplitHostPort(addr)
		if splitErr != nil {
			host = addr
			port = "3022"
		}
		suffix := "." + cluster
		if host != "" && !strings.HasSuffix(host, suffix) {
			if retryErr := base(net.JoinHostPort(host+suffix, port), remote, key); retryErr == nil {
				return nil
			}
		}
		return err
	}, nil
}

func fetchClusterInfo(ctx context.Context, addr string) (string, []byte, []byte, error) {
	httpClient := &http.Client{Timeout: 15 * time.Second}
	return fetchClusterInfoWithClient(ctx, httpClient, "https://"+addr)
}

func fetchClusterInfoWithClient(ctx context.Context, httpClient *http.Client, baseURL string) (string, []byte, []byte, error) {
	pingReq, err := http.NewRequestWithContext(ctx, http.MethodGet, baseURL+"/webapi/ping", nil)
	if err != nil {
		return "", nil, nil, err
	}
	pingResp, err := httpClient.Do(pingReq)
	if err != nil {
		return "", nil, nil, fmt.Errorf("error conectando al proxy %s: %w", baseURL, err)
	}
	defer pingResp.Body.Close()

	pingBody, err := readLimitedBody(pingResp.Body, maxHTTPBodyBytes)
	if err != nil {
		return "", nil, nil, fmt.Errorf("error leyendo respuesta de ping: %w", err)
	}
	if pingResp.StatusCode < 200 || pingResp.StatusCode >= 300 {
		return "", nil, nil, fmt.Errorf("el proxy rechazó /webapi/ping (%d): %s", pingResp.StatusCode, truncateErrorBody(pingBody))
	}

	var ping pingResponse
	if err := json.Unmarshal(pingBody, &ping); err != nil {
		return "", nil, nil, fmt.Errorf("respuesta /webapi/ping inválida: %w", err)
	}

	caReq, err := http.NewRequestWithContext(ctx, http.MethodGet, baseURL+"/webapi/auth/export?type=tls", nil)
	if err != nil {
		return ping.ClusterName, nil, nil, err
	}
	caResp, err := httpClient.Do(caReq)
	if err != nil {
		return ping.ClusterName, nil, nil, fmt.Errorf("error obteniendo CA del clúster: %w", err)
	}
	defer caResp.Body.Close()

	rawCA, err := readLimitedBody(caResp.Body, maxHTTPBodyBytes)
	if err != nil {
		return ping.ClusterName, nil, nil, fmt.Errorf("error leyendo CA del clúster: %w", err)
	}
	if caResp.StatusCode < 200 || caResp.StatusCode >= 300 {
		return ping.ClusterName, nil, nil, fmt.Errorf("error obteniendo CA TLS (%d): %s", caResp.StatusCode, truncateErrorBody(rawCA))
	}

	var rawHostCA []byte
	hostCAReq, err := http.NewRequestWithContext(ctx, http.MethodGet, baseURL+"/webapi/auth/export?type=host", nil)
	if err == nil {
		if hostCAResp, hostErr := httpClient.Do(hostCAReq); hostErr == nil {
			defer hostCAResp.Body.Close()
			if hostCAResp.StatusCode >= 200 && hostCAResp.StatusCode < 300 {
				if data, readErr := readLimitedBody(hostCAResp.Body, maxHTTPBodyBytes); readErr == nil {
					rawHostCA = data
				}
			}
		}
	}

	return ping.ClusterName, rawCA, rawHostCA, nil
}

// Login authenticates with Teleport using username, password, and optional 6-digit TOTP.
func Login(proxyHost, user, password, otpCode string) (string, error) {
	mu.Lock()
	defer mu.Unlock()

	if proxyHost == "" || user == "" || password == "" {
		return "", errors.New("proxy, username y password son obligatorios")
	}

	addr := normalizeProxyAddr(proxyHost)
	ctx, cancel := context.WithTimeout(context.Background(), 30*time.Second)
	defer cancel()

	cName, rawCA, rawHostCA, err := fetchClusterInfo(ctx, addr)
	if err != nil {
		return "", err
	}

	pPEM, tPub, sPub, err := generateKeyPair()
	if err != nil {
		return "", fmt.Errorf("error generando llaves: %w", err)
	}

	payload, err := json.Marshal(authLoginReq{
		User:      user,
		Password:  password,
		TOTPCode:  otpCode,
		SSHPubKey: sPub,
		TLSPubKey: tPub,
		TTL:       12 * time.Hour,
	})
	if err != nil {
		return "", err
	}

	httpClient := &http.Client{Timeout: 25 * time.Second}
	req, err := http.NewRequestWithContext(
		ctx,
		http.MethodPost,
		"https://"+addr+"/v1/webapi/mfa/login/finish",
		bytes.NewReader(payload),
	)
	if err != nil {
		return "", err
	}
	req.Header.Set("Content-Type", "application/json")

	resp, err := httpClient.Do(req)
	if err != nil {
		return "", fmt.Errorf("error en login Teleport: %w", err)
	}
	defer resp.Body.Close()

	body, err := readLimitedBody(resp.Body, maxHTTPBodyBytes)
	if err != nil {
		return "", fmt.Errorf("error leyendo respuesta de login: %w", err)
	}
	if resp.StatusCode < 200 || resp.StatusCode >= 300 {
		return "", fmt.Errorf("login rechazado (%d): %s", resp.StatusCode, truncateErrorBody(body))
	}

	var loginResp authLoginResp
	if err := json.Unmarshal(body, &loginResp); err != nil {
		return "", fmt.Errorf("respuesta inválida de Teleport: %w", err)
	}
	if len(loginResp.TLSCert) == 0 {
		return "", errors.New("Teleport no devolvió certificado TLS de cliente")
	}

	pool, err := x509.SystemCertPool()
	if err != nil || pool == nil {
		pool = x509.NewCertPool()
	}
	if len(rawCA) > 0 {
		pool.AppendCertsFromPEM(rawCA)
	}

	userCert, err := tls.X509KeyPair(loginResp.TLSCert, pPEM)
	if err != nil {
		return "", fmt.Errorf("error cargando certificado TLS de usuario: %w", err)
	}
	host, _, _ := net.SplitHostPort(addr)
	creds := client.LoadTLS(&tls.Config{
		Certificates: []tls.Certificate{userCert},
		RootCAs:      pool,
		ServerName:   host,
		MinVersion:   tls.VersionTLS12,
	})
	if apiClient != nil {
		_ = apiClient.Close()
	}

	var hostKeyBlobs [][]byte
	for _, hs := range loginResp.HostSigners {
		hostKeyBlobs = append(hostKeyBlobs, hs.HostCertificates...)
		hostKeyBlobs = append(hostKeyBlobs, hs.Certs...)
	}
	if len(rawHostCA) > 0 {
		hostKeyBlobs = append(hostKeyBlobs, rawHostCA)
	}
	hostCAs := parseSSHHostKeys(hostKeyBlobs...)
	hostKeyCB, _ := buildHostKeyCallback(hostCAs, cName)

	var certSigner ssh.Signer
	if len(loginResp.Cert) > 0 {
		if pubKey, _, _, _, err := ssh.ParseAuthorizedKey(loginResp.Cert); err == nil {
			if sshCert, ok := pubKey.(*ssh.Certificate); ok {
				if rawPriv, err := ssh.ParseRawPrivateKey(pPEM); err == nil {
					if baseSigner, err := ssh.NewSignerFromKey(rawPriv); err == nil {
						certSigner, _ = ssh.NewCertSigner(sshCert, baseSigner)
					}
				}
			}
		}
	}

	var c *client.Client
	if certSigner != nil && hostKeyCB != nil {
		if pClient, pErr := proxy.NewClient(ctx, proxy.ClientConfig{
			ProxyAddress:      addr,
			TLSRoutingEnabled: true,
			TLSConfigFunc: func(cluster string) (*tls.Config, error) {
				return &tls.Config{
					Certificates: []tls.Certificate{userCert},
					RootCAs:      pool,
					MinVersion:   tls.VersionTLS12,
				}, nil
			},
			SSHConfig: tssh.ClientConfig{
				User: user,
				PublicKeyAuth: tssh.PublicKeyAuthConfig{
					Signers: func() ([]ssh.Signer, error) {
						return []ssh.Signer{certSigner}, nil
					},
				},
				HostKeyCallback: hostKeyCB,
			},
			DialTimeout: 20 * time.Second,
		}); pErr == nil {
			if authCfg, cfgErr := pClient.ClientConfig(ctx, cName); cfgErr == nil {
				c, err = client.New(ctx, authCfg)
			}
			_ = pClient.Close()
		}
	}
	if c == nil {
		c, err = client.New(ctx, client.Config{
			Addrs:       []string{addr},
			Credentials: []client.Credentials{creds},
		})
		if err != nil {
			return "", fmt.Errorf("error creando cliente Teleport API: %w", err)
		}
	}

	apiClient = c
	proxyAddr = addr
	clusterName = cName
	username = user
	privKeyPEM = pPEM
	tlsPubPEM = tPub
	sshSigner = certSigner
	sshHostKeyCB = hostKeyCB
	userTLSCert = userCert
	caPool = pool
	caPEM = rawCA

	info := sessionInfo{
		Proxy:    addr,
		Username: user,
		Cluster:  cName,
		Active:   true,
	}
	b, err := json.Marshal(info)
	return string(b), err
}

// Status returns the current active Teleport session as JSON.
func Status() (string, error) {
	mu.Lock()
	defer mu.Unlock()

	if apiClient == nil {
		b, _ := json.Marshal(sessionInfo{Active: false})
		return string(b), nil
	}

	info := sessionInfo{
		Proxy:    proxyAddr,
		Username: username,
		Cluster:  clusterName,
		Active:   true,
	}
	b, err := json.Marshal(info)
	return string(b), err
}

// ListDatabases lists databases accessible in the authenticated Teleport cluster.
func ListDatabases() (string, error) {
	mu.Lock()
	c := apiClient
	mu.Unlock()

	if c == nil {
		return "", errors.New("no hay sesión activa de Teleport")
	}

	ctx, cancel := context.WithTimeout(context.Background(), 20*time.Second)
	defer cancel()

	dbs, err := c.GetDatabases(ctx)
	if err != nil {
		return "", fmt.Errorf("error listando bases de datos: %w", err)
	}

	out := make([]databaseInfo, 0, len(dbs))
	for _, d := range dbs {
		out = append(out, databaseInfo{
			Name:        d.GetName(),
			Protocol:    d.GetProtocol(),
			URI:         d.GetURI(),
			Description: d.GetDescription(),
			Users:       []string{},
			Names:       []string{},
			Labels:      d.GetAllLabels(),
		})
	}
	b, err := json.Marshal(out)
	return string(b), err
}

// StartTunnel opens a local TCP listener on 127.0.0.1:<free_port> and forwards
// connections to the Teleport database using mTLS + ALPN (`--tunnel` mode).
func StartTunnel(dbName, dbUser, dbSchemaName, protocol string) (int, error) {
	mu.Lock()
	c := apiClient
	addr := proxyAddr
	user := username
	pPEM := privKeyPEM
	tPub := tlsPubPEM
	pool := caPool
	mu.Unlock()

	if c == nil {
		return 0, errors.New("no hay sesión activa de Teleport")
	}

	ctx, cancel := context.WithTimeout(context.Background(), 20*time.Second)
	defer cancel()

	certs, err := c.GenerateUserCerts(ctx, proto.UserCertsRequest{
		TLSPublicKey: tPub,
		Username:     user,
		Expires:      time.Now().Add(12 * time.Hour),
		RouteToDatabase: proto.RouteToDatabase{
			ServiceName: dbName,
			Protocol:    protocol,
			Username:    dbUser,
			Database:    dbSchemaName,
		},
		Usage: proto.UserCertsRequest_Database,
	})
	if err != nil {
		return 0, fmt.Errorf("error generando certificado de base de datos: %w", err)
	}

	tlsCert, err := tls.X509KeyPair(certs.TLS, pPEM)
	if err != nil {
		return 0, fmt.Errorf("error cargando certificado TLS de BD: %w", err)
	}

	alpnProto := "teleport-" + strings.ToLower(strings.TrimSpace(protocol))
	host, _, _ := net.SplitHostPort(addr)

	tlsCfg := &tls.Config{
		Certificates: []tls.Certificate{tlsCert},
		RootCAs:      pool,
		ServerName:   host,
		NextProtos:   []string{alpnProto},
		MinVersion:   tls.VersionTLS12,
	}

	listener, err := net.Listen("tcp", "127.0.0.1:0")
	if err != nil {
		return 0, fmt.Errorf("error abriendo puerto local: %w", err)
	}
	localPort := listener.Addr().(*net.TCPAddr).Port

	tunnelCtx, tunnelCancel := context.WithCancel(context.Background())

	go func() {
		for {
			localConn, err := listener.Accept()
			if err != nil {
				select {
				case <-tunnelCtx.Done():
					return
				default:
					continue
				}
			}
			go pipeConn(tunnelCtx, localConn, addr, tlsCfg)
		}
	}()

	mu.Lock()
	tunnels[localPort] = &activeTunnel{
		listener: listener,
		cancel:   tunnelCancel,
	}
	mu.Unlock()

	return localPort, nil
}

func pipeConn(ctx context.Context, local net.Conn, proxyAddr string, tlsCfg *tls.Config) {
	defer local.Close()

	dialer := &tls.Dialer{Config: tlsCfg}
	remote, err := dialer.DialContext(ctx, "tcp", proxyAddr)
	if err != nil {
		return
	}
	defer remote.Close()

	var wg sync.WaitGroup
	wg.Add(2)
	go func() {
		defer wg.Done()
		_, _ = io.Copy(remote, local)
		if tc, ok := remote.(*tls.Conn); ok {
			_ = tc.CloseWrite()
		}
	}()
	go func() {
		defer wg.Done()
		_, _ = io.Copy(local, remote)
		if lc, ok := local.(*net.TCPConn); ok {
			_ = lc.CloseWrite()
		}
	}()
	wg.Wait()
}

// StartSSHTunnel opens a local TCP listener on 127.0.0.1:<free_port> and forwards
// connections via Teleport SSH (`tsh ssh -N -L <local>:<remoteHost>:<remotePort> <sshUser>@<sshNode>`).
func StartSSHTunnel(sshUser, sshNode, remoteHost string, remotePort int) (int, error) {
	mu.Lock()
	c := apiClient
	addr := proxyAddr
	cName := clusterName
	user := username
	signer := sshSigner
	hostKeyCB := sshHostKeyCB
	uCert := userTLSCert
	pool := caPool
	mu.Unlock()

	if c == nil || signer == nil {
		return 0, errors.New("no hay sesión SSH activa de Teleport")
	}
	if hostKeyCB == nil {
		return 0, errors.New("no hay CA de host SSH confiable en la sesión de Teleport; vuelve a iniciar sesión")
	}
	if sshUser == "" || sshNode == "" || remoteHost == "" || remotePort <= 0 {
		return 0, errors.New("sshUser, sshNode, remoteHost y remotePort son obligatorios")
	}

	tunnelCtx, tunnelCancel := context.WithCancel(context.Background())

	pClient, err := proxy.NewClient(tunnelCtx, proxy.ClientConfig{
		ProxyAddress:      addr,
		TLSRoutingEnabled: true,
		TLSConfigFunc: func(cluster string) (*tls.Config, error) {
			return &tls.Config{
				Certificates: []tls.Certificate{uCert},
				RootCAs:      pool,
				MinVersion:   tls.VersionTLS12,
			}, nil
		},
		SSHConfig: tssh.ClientConfig{
			User: user,
			PublicKeyAuth: tssh.PublicKeyAuthConfig{
				Signers: func() ([]ssh.Signer, error) {
					return []ssh.Signer{signer}, nil
				},
			},
			HostKeyCallback: hostKeyCB,
		},
		DialTimeout: 20 * time.Second,
	})
	if err != nil {
		tunnelCancel()
		return 0, fmt.Errorf("error conectando al proxy SSH de Teleport: %w", err)
	}

	target := sshNode
	if !strings.Contains(target, ":") {
		target = target + ":3022"
	}
	nodeConn, _, err := pClient.DialHost(tunnelCtx, target, cName, nil)
	if err != nil {
		tunnelCancel()
		_ = pClient.Close()
		return 0, fmt.Errorf("error conectando al nodo %s: %w", sshNode, err)
	}

	sshConn, chans, reqs, err := ssh.NewClientConn(nodeConn, target, &ssh.ClientConfig{
		User:            sshUser,
		Auth:            []ssh.AuthMethod{ssh.PublicKeys(signer)},
		HostKeyCallback: hostKeyCB,
	})
	if err != nil {
		tunnelCancel()
		_ = nodeConn.Close()
		_ = pClient.Close()
		return 0, fmt.Errorf("error autenticando SSH como %s@%s: %w", sshUser, sshNode, err)
	}
	sshClient := ssh.NewClient(sshConn, chans, reqs)

	listener, err := net.Listen("tcp", "127.0.0.1:0")
	if err != nil {
		tunnelCancel()
		_ = sshClient.Close()
		_ = pClient.Close()
		return 0, fmt.Errorf("error abriendo puerto local: %w", err)
	}
	localPort := listener.Addr().(*net.TCPAddr).Port
	remoteAddr := fmt.Sprintf("%s:%d", remoteHost, remotePort)

	go func() {
		defer sshClient.Close()
		defer pClient.Close()
		for {
			localConn, err := listener.Accept()
			if err != nil {
				select {
				case <-tunnelCtx.Done():
					return
				default:
					continue
				}
			}
			go pipeGenericConn(tunnelCtx, localConn, func() (net.Conn, error) {
				return sshClient.Dial("tcp", remoteAddr)
			})
		}
	}()

	mu.Lock()
	tunnels[localPort] = &activeTunnel{
		listener: listener,
		cancel:   tunnelCancel,
	}
	mu.Unlock()

	return localPort, nil
}

func pipeGenericConn(ctx context.Context, local net.Conn, dialRemote func() (net.Conn, error)) {
	defer local.Close()

	remote, err := dialRemote()
	if err != nil {
		return
	}
	defer remote.Close()

	done := make(chan struct{}, 2)
	go func() {
		_, _ = io.Copy(remote, local)
		done <- struct{}{}
	}()
	go func() {
		_, _ = io.Copy(local, remote)
		done <- struct{}{}
	}()
	select {
	case <-done:
	case <-ctx.Done():
	}
}

// StopTunnel closes a single local tunnel by its local port.
func StopTunnel(localPort int) error {
	mu.Lock()
	t, ok := tunnels[localPort]
	if ok {
		delete(tunnels, localPort)
	}
	mu.Unlock()

	if ok {
		t.cancel()
		_ = t.listener.Close()
	}
	return nil
}

// StopAllTunnels closes all active local tunnels.
func StopAllTunnels() {
	mu.Lock()
	all := tunnels
	tunnels = make(map[int]*activeTunnel)
	mu.Unlock()

	for _, t := range all {
		t.cancel()
		_ = t.listener.Close()
	}
}

// Logout closes all tunnels and clears the in-memory Teleport session.
func Logout() error {
	StopAllTunnels()
	mu.Lock()
	defer mu.Unlock()
	if apiClient != nil {
		_ = apiClient.Close()
		apiClient = nil
	}
	proxyAddr = ""
	clusterName = ""
	username = ""
	privKeyPEM = nil
	tlsPubPEM = nil
	sshSigner = nil
	sshHostKeyCB = nil
	userTLSCert = tls.Certificate{}
	caPool = nil
	caPEM = nil
	return nil
}
