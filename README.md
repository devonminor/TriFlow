# TriFlow — Native Indoor Cycling & Triathlon App (iOS, macOS, watchOS)

TriFlow is a native SwiftUI multiplatform training app built for **Wahoo KICKR CORE II** (including the **Zwift Cog & Click**), **Polar H10**, **Apple Watch**, **Apple Health / Fitness (with Exertion Level)**, and **Strava**.

---

## Features Built in Phase 1

- **Quick Onboarding (Imperial Default)**: Select Imperial (`mi`, `mph`, `ft`, `lb`) or Metric, Language, Name, Age, Weight, FTP, and Weekly Triathlon Schedule (`4× Lift / 3× Swim / 3× Run / 2× Bike`).
- **Wahoo KICKR CORE II Control (BLE FTMS `0x1826`)**:
  - **ERG Mode**: Pin exact target power (e.g., `180 W`) or follow structured `.zwo` intervals, with anti-death-spiral guard and `±5W` / `±2%` live nudges.
  - **Instant Override**: 1-tap toggle from ERG to **SIM** or **Free Ride** anytime so you can push whatever wattage you want.
  - **24-Speed Virtual Shifting (Zwift Cog)**: Cadence-driven road-physics virtual shifting (adapted from `steffenr/zwo-trainer`) via touch paddles, Mac keyboard (`[`/`]`), **OpenBikeControl** BLE devices/bridges (`BikeControl`), or **Zwift Click**.
- **Dual 3D Worlds**:
  - **Virtual World**: Metal-backed SceneKit 3D procedural courses (*Coastal Island*, *Alpine Col*, *Desert Canyon*, *Sunset Velodrome*) with dynamic slope pitch and glowing interval gates.
  - **Live World**: Apple MapKit 3D realistic satellite flyover chase camera tracking your exact position along any imported `.gpx` route (parsed via open-source `CoreGPX` + elevation smoothing).
- **Polar H10 + Apple Watch Integration**:
  - Reads Polar H10 BLE Heart Rate + raw RR intervals (`0x180D`).
  - **TriFlowWatch (`watchOS 11`)**: Live power/cadence/speed/gear display, **side-by-side Polar H10 Chest vs. Apple Watch Optical Wrist HR comparison (`±bpm` delta)**, remote ERG/shifting controls, and a swipeable native **`NowPlayingView`** to skip audio tracks & control volume from your wrist.
- **Apple Health / Fitness (with Exertion Level) & Strava Sync**:
  - Writes full cycling power, cadence, speed, distance, HR, calories, and **iOS 18 `HKQuantityType(.workoutEffortScore)` (1–10 Exertion Level)** to Apple Fitness (including automatic Mac → iCloud → iPhone relay).
  - Direct **Strava API v3 OAuth2** + binary **FIT 2.0** upload (plus `.fit` file export).

---

## Testing on Your iPhone, Mac & Apple Watch

### Option 1 — Fastest (2 Minutes Directly from Xcode on Your Mac)
1. Install XcodeGen once (if not already installed):
   ```bash
   brew install xcodegen
   ```
2. Generate the Xcode project:
   ```bash
   cd TriFlow
   xcodegen generate
   open TriFlow.xcodeproj
   ```
3. In Xcode → **Signing & Capabilities** (for both `TriFlow` and `TriFlowWatch`):
   - Select your **Apple Developer Team**
   - Change the Bundle Identifier prefix if `com.triflow.app` is already taken (e.g., `com.<yourname>.triflow`, and update `WKCompanionAppBundleIdentifier` in `TriWatch/Resources/Info.plist` to match).
4. Select your **iPhone** (USB or Wi-Fi) or **My Mac** as the run destination and press **`⌘R`**!
   - Installing on your iPhone automatically offers `TriFlowWatch` on your paired Apple Watch.
   - No bike nearby yet? Tap **Sensors → Built-in Trainer & Polar H10 Simulator** (or just tap **Start Ride**) to test all 3D worlds, ERG overrides, virtual gears, Effort Rating, Apple Health, and Strava immediately.

### Option 2 — Automated Apple TestFlight Upload (via GitHub Actions `macos-15`)
1. Push this repository to GitHub (private or public).
2. In **App Store Connect → Users & Access → Integrations → App Store Connect API**, create a Key with **App Manager** role and download the `.p8` file.
3. Create the app record in App Store Connect matching your Bundle ID (e.g., `com.<yourname>.triflow`).
4. Add these 4 Repository Secrets in GitHub (`Settings → Secrets and variables → Actions`):
   - `APPLE_TEAM_ID` — your 10-character Apple Developer Team ID
   - `ASC_KEY_ID` — your App Store Connect API Key ID
   - `ASC_ISSUER_ID` — your App Store Connect Issuer UUID
   - `ASC_KEY_P8_BASE64` — `base64 -i AuthKey_XXXXXX.p8 | pbcopy`
5. Run **Actions → Build & Upload to Apple TestFlight** (or push a tag like `v1.0.0`). Your build will appear in TestFlight on your iPhone & Apple Watch!
