[README.md](https://github.com/user-attachments/files/37025601/README.md)
<div align="center">
  <img src="assets/gluvo-banner.png" alt="Gluvo — Glucose, Connected" width="100%" />
  <br />
  <p><strong>An independent iOS companion for compatible Sibionics GS1 sensors.</strong></p>
  <p>
    <img alt="Platform" src="https://img.shields.io/badge/platform-iOS-111827?logo=apple&logoColor=white" />
    <img alt="Built with Flutter" src="https://img.shields.io/badge/built%20with-Flutter-02569B?logo=flutter&logoColor=white" />
    <img alt="Status" src="https://img.shields.io/badge/status-development-orange" />
  </p>
</div>

---

## Beta status and important disclaimer

> [!WARNING]
> **BETA SOFTWARE — USE AT YOUR OWN RISK.** Gluvo is currently in beta and is under active development. It may contain bugs, display incomplete or inaccurate information, lose data, or stop working unexpectedly. Features and sensor compatibility may change without notice.
>
> **Gluvo is not a medical device and is not intended for diagnosis, treatment, or medical decision-making.** Do not use Gluvo as a substitute for your CGM manufacturer's app, approved medical equipment, professional medical advice, or your healthcare team's instructions. Do not make insulin or other treatment decisions based solely on information displayed by Gluvo. Confirm readings using the method recommended by your sensor manufacturer and healthcare professional.
>
> To the extent permitted by applicable law, the developer and contributors disclaim responsibility for harm, loss, or damages arising from the use of this beta software, including reliance on readings, alerts, or records displayed by the app. Nothing in this notice excludes liability that cannot legally be excluded or limits any rights you may have under applicable law.

By installing or using the beta, you acknowledge that you understand its experimental status and accept the risks of testing unfinished software. If you are not comfortable with these limitations, do not install or use the beta.

## About Gluvo

**Gluvo** is an independent iOS project focused on connecting to compatible Sibionics GS1 continuous glucose monitoring (CGM) sensors and presenting glucose data in a clear, useful interface.

The project is built with Flutter and includes native iOS integration for Live Activities. It is a community-developed project and is not an official Sibionics or Juggluco product.

## Features

- **Bluetooth sensor connection** — discover and connect to a compatible sensor over Bluetooth Low Energy.
- **Glucose readings and trends** — view received readings and trend information.
- **Glucose history and statistics** — review stored readings across selectable time periods.
- **Calibration and smoothing** — tools for handling and displaying readings.
- **Alerts** — configurable app notifications, including connection-related notifications.
- **iOS Live Activities** — show the latest available glucose information on supported iOS versions and devices.
- **Nightscout integration** — sync supported treatment records with a configured Nightscout site.
- **Insulin records** — manually record doses for logging; Gluvo does not calculate doses.
- **Localization and appearance** — language, units, and light/dark appearance settings.

> Feature availability may depend on the sensor, iOS version, device permissions, and current project state. This project is under active development.

## Screenshots

### Home
![Gluvo Home](assets/screenshot-home.png)

### History
![Gluvo History](assets/screenshot-history.png)

### Connection
![Gluvo Connection](assets/screenshot-connection.png)

### Settings
![Gluvo Settings](assets/screenshot-settings.png)

## Installation (IPA)

The recommended installation method for testers is **Sideloadly**. Download the latest IPA from the repository's [GitHub Releases](https://github.com/liongame4334/Juggluco-for-ios/releases/latest) page.

1. Download the latest `Gluvo.ipa` from GitHub Releases.
2. Download and open [Sideloadly](https://sideloadly.io/) on Windows or macOS.
3. Connect your iPhone to the computer with a USB cable and unlock it. If prompted, tap **Trust This Computer** on the iPhone.
4. Drag the downloaded IPA into Sideloadly.
5. Enter your own Apple ID in Sideloadly to sign the app, then start the installation.
6. When installation finishes, on the iPhone open **Settings → General → VPN & Device Management** (the wording can vary by iOS version), select the developer profile if prompted, and trust it.
7. Open Gluvo from the Home Screen.

**Signing note:** Apps installed with a free Apple ID may need to be re-signed and reinstalled periodically (commonly after 7 days). Signing limits and behavior depend on the Apple account and signing method. Sideloadly's documentation has the latest details.

**Safety:** Only install IPA files from a source you trust. Do not share your Apple ID password or verification codes with anyone. Gluvo is an independent, unofficial project and is not distributed through the Apple App Store unless explicitly announced.

## Requirements

- A compatible iPhone and supported iOS version (iOS 15.6 or higher is required.)
- A compatible Sibionics GS1 sensor for sensor functionality
- Bluetooth enabled and the required iOS permissions granted
- A computer running Windows or macOS for Sideloadly installation

## Development setup

Gluvo is a Flutter project. The following steps are for contributors who want to explore or build the project locally. A Mac with Xcode is required to build and sign the iOS app:

1. Install the Flutter SDK and Xcode.
2. Clone this repository:

   ```bash
   git clone https://github.com/liongame4334/Juggluco-for-ios.git
   cd Juggluco-for-ios
   ```

3. Fetch the Flutter dependencies:

   ```bash
   flutter pub get
   ```

4. Open the iOS workspace in Xcode when native iOS configuration or signing is required:

   ```bash
   open ios/Runner.xcworkspace
   ```

5. Connect a test iPhone, select the appropriate signing team in Xcode, then build and run the app.

> A working Xcode/macOS environment is required for iOS builds. The exact setup may change as the project evolves.

## Project structure

```text
.
├── lib/             # Flutter application code
├── liveactivity/    # Native iOS Live Activities integration
├── sibalgo/         # Sibionics algorithm component
├── pubspec.yaml     # Flutter dependencies and project metadata
└── README.md
```

## Privacy and data

Glucose readings and settings are handled by the app to provide its features. If you enable an external integration such as Nightscout, relevant data may be sent to the server you configure. Only connect services you trust, protect your credentials, and review the code before using the app with personal health data.

## Medical and safety notice

Gluvo is a software project for displaying and recording data. It is **not a medical device**, does not replace professional medical advice, and must not be relied on as the sole basis for treatment decisions. Always follow the instructions provided with your sensor and your healthcare team's guidance. Verify readings and alerts using the methods recommended by your sensor manufacturer and healthcare professional.

Gluvo records manually entered insulin doses but **does not calculate insulin doses or recommend treatment**.

## Project status

Gluvo is currently **beta software** and is not a stable release. Features, compatibility, data handling, and setup steps may change. Bugs and unexpected behavior are possible. Please check the repository's Issues, Releases, and commit history for current development status.

## Credits and licensing

This project includes a `sibalgo` component whose package metadata identifies the Sibionics V1.1.6A algorithm as based on **JugglucoNG** and **GPL-3.0**. Please review the applicable upstream license and notices before redistributing this repository or binaries. Keep required copyright and license notices intact.

Gluvo is an independent, unofficial project. It is not affiliated with, endorsed by, or supported by Sibionics or the developers of Juggluco/JugglucoNG. Product and project names are used only to describe compatibility and upstream attribution.

---


---

## Copyright & License

Copyright (c) 2026 liongame4334.

Gluvo is an independent project based on
JugglucoNG components.

This project includes code derived from
JugglucoNG and is distributed under the
GNU General Public License v3.0 (GPL-3.0).

Original JugglucoNG project:
https://github.com/pannal/JugglucoNG

Gluvo contains original branding, visual assets,
interface designs and other contributions
created by liongame4334.

Third-party components retain their respective
copyright notices and license terms.

See LICENSE for the complete license.


## Modification Notice

Gluvo is a modified and independently developed
project based on JugglucoNG components.

Modifications and original development by
liongame4334.

First Gluvo development: 2026.




<div align="center">
  <strong>GLUVO</strong><br />
  <sub>Glucose, Connected.</sub>
</div>
