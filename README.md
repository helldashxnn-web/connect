# MENNTALIST Connect Native 2.0.3 — IP Update (based on 2.0.2 NewVPS-TLS)

App-only update. iOS 17+. Direct HTTPS 78.17.240.16:18766. No DNS, WebView or SSH tunnel. The working server, panel and Worker are unchanged.

Replace files in the existing GitHub repository with the contents of this ZIP (project, app directory and codemagic.yaml at repository root). Run the same workflow and sign the IPA using the existing signing identity and bundle ID com.menntalist.connect.

This build is based on the complete 2.0.2 NewVPS-TLS project and changes only the endpoint and build/version metadata. The VPS itself is unchanged; its public IP has changed. It preserves the per-IP ATS exception, exact certificate SHA-256 pin, TLS 1.2 minimum, fresh TLS session on pairing, redirect rejection, and network error codes. Keychain credentials are scoped to the new host and port, so the first connection requires verification and pairing unless already paired with the new IP using this Keychain namespace.

Check the certificate SHA-256 in a trusted SSH session: `openssl x509 -in /etc/menntalist-connect-native-api/server.crt -noout -fingerprint -sha256`. Compare the entire fingerprint before accepting it in the app. If a new pairing is needed, run `menntalist-connect-pair` on the existing VPS; this revokes its previous device token. Never share the pairing code or token.

Static checks only on Linux: no Xcode build or device test. The build script checks the ATS exception in the actual built Info.plist.

After an IP change, check the native API Host allow-list before pairing. From the VPS, a GET to /api/ping with Host 78.17.240.16:18766 must succeed. Do not reinstall the service or replace the certificate unnecessarily.
