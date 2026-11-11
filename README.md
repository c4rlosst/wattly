<p align="center">
  <img src="branding/icon-512.png" alt="Wattly logo: a W inside a usage ring" width="140">
</p>

<h1 align="center">wattly</h1>

<p align="center">
  Track your dorm's electricity use in kWh and cost.<br>
  Log devices or scan your meter, then see how much you use each billing cycle.
</p>

<p align="center">
  <a href="https://c4rlosst.github.io/wattly/"><b>Open the app →</b></a>
</p>

<p align="center">
  <img src="docs/screenshots/usage.jpg" alt="Usage dashboard with meter chart and lower-left add button" width="19%">
  <img src="docs/screenshots/log-usage.jpg" alt="Log usage sheet" width="19%">
  <img src="docs/screenshots/history.jpg" alt="History with meter increases and a Cycles link" width="19%">
  <img src="docs/screenshots/settings.jpg" alt="Settings with electricity rate and billing cycle" width="19%">
  <img src="docs/screenshots/currency.jpg" alt="Currency picker" width="19%">
</p>

## Quick start

1. In **Settings**, choose your **Currency** and enter the **Price per kWh** from your dorm or utility bill.
2. Tap **+** at the lower left of **Usage** or **History**. Choose **Device** to estimate usage from watts and hours (`kWh = W × h ÷ 1000`), or **Meter reading** to log the cumulative kWh shown on your meter.
3. Type the meter reading or tap **Scan meter** and line up the digits in the camera guide. Check the detected number before saving.
4. In **Settings → Billing cycle → Monthly reset**, pick the day your billing cycle starts. Shorter months use their last day. Log a meter reading on your reset day for a more accurate cycle total.

## What you can track

- **Usage and cost.** Switch between Today, Week and Month, then tap a bar to see its dates and kWh. Wattly uses meter readings when it can measure usage and shows device estimates alongside them. Meter bars group each increase by the date of the later reading.
- **Billing cycle history.** Open **History → Cycles** to compare usage and cost. Wattly labels incomplete meter coverage. Device entries keep the rate you logged them with, and meter costs use your current rate. Changing the reset day regroups your existing readings and logs.
- **Saved devices and currency.** Save a device’s wattage for quicker logging. Choose a listed currency such as Philippine pesos, US dollars or euros, or enter your own symbol.
- **Appearance.** Wattly opens in Light mode by default. Choose Dark or Auto in Settings. On desktop, the app stays centered in a phone-width column.

## Put it on your phone

Open [Wattly](https://c4rlosst.github.io/wattly/) in your browser and add it to your Home Screen.

- **iPhone.** In Safari, open **Share → Add to Home Screen**, turn on **Open as Web App** if shown, then tap **Add**. [Apple’s guide](https://support.apple.com/guide/iphone/iphea86e5236/ios)
- **Android.** In Chrome, open the menu and follow the install prompt. [Chrome’s guide](https://support.google.com/chrome/answer/9658361?co=GENIE.Platform%3DAndroid)

## Data and privacy

Wattly saves readings, device logs and settings on your device. It also reads meter images there. Clearing the site’s data erases your history. You need an internet connection to open the app and download the scanner’s text recognition library when first needed.

## Run it yourself

Built with [Flutter](https://flutter.dev). GitHub Pages uses Flutter 3.47.7.

```sh
flutter pub get
flutter test
flutter run -d chrome
```

The [GitHub Pages workflow](.github/workflows/pages.yml) runs tests, builds the web app and deploys it when you push to `main`.

## Project layout

| Path | What's there |
| --- | --- |
| `lib/calc.dart` | The kWh, cost and chart-bucket maths |
| `lib/cycle_history.dart` | Billing cycle totals and comparisons |
| `lib/store.dart` | App state, saved on the device |
| `lib/screens/` | Dashboard, history, settings, log-usage sheet, currency picker |
| `lib/theme.dart`, `lib/widgets.dart` | iOS-style colours and shared widgets |
| `web/ocr.js`, `web/lcd.js` | Camera scanning and meter digit recognition |
| `branding/` | Logo and icon sources |
