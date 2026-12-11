# MENNTALIST Connect Native 2.0.1 — TLS hotfix

App-only update. iOS 17+. Direct HTTPS 208.123.185.184:18766. No DNS, WebView or SSH tunnel. Do not reinstall server, regenerate certificate or change panel.py/worker.py.

Replace files in existing GitHub repository with the contents of this ZIP (project, app directory and codemagic.yaml at repository root). Run same workflow; sign IPA with existing signing method and same bundle ID.

Scoped ATS exception for exact IP is required for self-signed certificate. App still uses HTTPS TLS 1.2+, verifies exact SHA-256 pin previously confirmed by user, rejects redirects and mismatched pins. No global ATS exception. Existing Keychain service and bundle ID unchanged. Verify server fingerprint in trusted SSH terminal before accepting. If no unused pairing code remains, existing server command menntalist-connect-pair revokes old device token and generates new code; do not share code or token.

Static checks only on Linux; no Xcode build or device test. Build script checks ATS exception in the final built Info.plist.
