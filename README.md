# MENNTALIST Connect Native 2.0.2 — New VPS + TLS Fix

App-only update. iOS 17+. Direct HTTPS 78.17.29.59:18766. No DNS, WebView or SSH tunnel. The working server, panel and Worker are unchanged.

Replace files in the existing GitHub repository with the contents of this ZIP (project, app directory and codemagic.yaml at repository root). Run the same workflow and sign the IPA using the existing signing identity and bundle ID com.menntalist.connect.

This build combines the TLS hotfix with the new VPS configuration. It preserves the per-IP ATS exception, exact certificate SHA-256 pin, TLS 1.2 minimum, fresh TLS session on pairing, redirect rejection, and network error codes. Keychain credentials are scoped to the new host and port, so the first connection requires verification and pairing unless already paired with the new VPS using this Keychain namespace.

Check the certificate SHA-256 in a trusted SSH session: `openssl x509 -in /etc/menntalist-connect-native-api/server.crt -noout -fingerprint -sha256`. Compare the entire fingerprint before accepting it in the app. If a new pairing is needed, run `menntalist-connect-pair` on the new VPS; this revokes its previous device token. Never share the pairing code or token.

Static checks only on Linux: no Xcode build or device test. The build script checks the ATS exception in the actual built Info.plist.
