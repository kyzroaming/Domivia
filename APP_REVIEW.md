# Domivia — App Review Information

This document is prepared for Apple App Review. It explains what Domivia is, where its source code and license can be verified, and how a reviewer can test the app.

## What Domivia is

Domivia is a VPN client published by KYZRoaming. It provides a US residential IP connection for normal, lawful everyday use such as banking, AI tools, office work, and system updates. The app uses the iOS Network Extension framework (packet tunnel) to route traffic through our servers. Video streaming, music streaming, adult content, gambling, and high-risk ports are blocked by design to keep the exit IP clean and the service stable for all customers.

## Source code is public

The complete client source code is publicly available for anyone to inspect and audit:

- Repository: https://github.com/kyzroaming/Domivia
- The source in this repository corresponds to the released client builds.

## License

Domivia is released under the GNU General Public License v3.0 (GPL-3.0). The full license text is in `LICENSE.md` in the root of the repository above.

## Upstream credit

Domivia is a modified version of the open-source Hiddify client (https://github.com/hiddify/hiddify-app). We thank the upstream authors and contributors. Our modifications include branding and UI, account sign-in and registration, traffic display, invites and Telegram binding, automatic updates, problem reporting and diagnostics, and the client download page. All modifications are published in the public repository above, in compliance with GPL-3.0.

## Independent brand

Domivia is an independent product of KYZRoaming. It is not an official Hiddify product and has no affiliation with or endorsement from the upstream project. The Domivia name, logo, and branding are our own; we do not use the upstream project's name or marks to promote the app.

## Test account

A demo account for App Review is provided in the App Review Information section of App Store Connect (sign-in required fields). Sign in with that account inside the app; the subscription and traffic are imported automatically after sign-in, and the reviewer can connect with one tap on the connection page. No additional setup, configuration files, or external tools are needed.

## Privacy

We only record account information, total traffic volume, and usage timestamps, for billing and troubleshooting. We do not record or inspect which websites customers visit, and we do not record visit duration. In-app diagnostics collect only crash logs, connection-failure records, and speed/latency records to help troubleshoot problems; they never collect visited websites. This is disclosed in the in-app user agreement and privacy notice shown on first launch.

## Support

Customer support is available through our Telegram bot: https://t.me/KYZRoaming_bot
