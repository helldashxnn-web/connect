# MENNTALIST Connect — iOS Xcode project

A lightweight native iOS shell for the existing MENNTALIST Connect web panel. The panel and all publishing logic remain on the VPS; the app only displays the panel in `WKWebView`.

## Project details

- Xcode project: `MENNTALISTConnect.xcodeproj`
- Scheme: `MENNTALISTConnect`
- App display name: `MENNTALIST Connect`
- Bundle identifier: `com.menntalist.connect`
- Minimum iOS: 16.0
- Web panel URL: `https://connect.menntalist.ru/`
- Persistent `WKWebsiteDataStore` is enabled so future secure session cookies can survive app restarts.
- Pull-to-refresh, retry screen, and same-host navigation restrictions are included.

## Build an unsigned IPA in Codemagic

1. Upload the contents of this folder to the root of a new GitHub repository (or replace the files in a dedicated repository).
2. Add that repository to Codemagic.
3. Select the workflow `MENNTALIST Connect IPA` from `codemagic.yaml`.
4. Start the build and download `MENNTALISTConnect-unsigned.ipa` from Artifacts.

The workflow follows the previously used unsigned-IPA approach: Xcode builds an arm64 iOS app with code signing disabled, then the script packages it as an IPA. This IPA is not installable on an iPhone until it is signed with a matching Apple certificate and provisioning profile. For Ad Hoc installation, the provisioning profile must include the target iPhone UDID and the App ID `com.menntalist.connect`.

## Server dependency

The app is pointed at `https://connect.menntalist.ru/`. The DNS A record already points to the VPS, but the separate Nginx virtual host, HTTPS certificate, and secure app access flow still need to be configured on the server. Until that is done, the app may show the connection/authentication screen; this does not mean the Xcode project failed to build.

To change the panel address, edit `MENNTALISTConnect/App/PanelConfiguration.swift`.

## Important separation

This project does not include or modify `panel.py`, `worker.py`, Chromium, Inject handling, or VK publishing. It is only an iOS client for the web panel.
