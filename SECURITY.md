# Security Policy

## Reporting a Vulnerability

Please report security or privacy issues through GitHub Security Advisories on
this repository. Avoid posting exploitable details in a public issue before a
fix is available.

## Sensitive Data Rules

Do not commit:

- Real user photos, videos, thumbnails, audio, or library exports.
- Apple development team IDs, provisioning profiles, certificates, or private
  signing material.
- API keys, model service tokens, cloud credentials, or personal email
  addresses.
- Local Xcode state such as `xcuserdata` or `*.xcuserstate`.

## Privacy-Sensitive Areas

Extra review is required for code that:

- Reads or writes Photos library assets.
- Changes deletion behavior.
- Sends metadata, embeddings, thumbnails, audio summaries, or raw media outside
  the device.
- Changes `PrivacyInfo.xcprivacy`, permission copy, or App Store privacy claims.
