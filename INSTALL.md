# Installing Pill Case on iPhone (Windows + AltStore + Free Apple ID)

No Mac is required. You sign and install `PillCase.ipa` directly from your Windows PC using **AltStore Classic** and your own free Apple ID.

> Verified against AltStore's current official Windows guide: https://faq.altstore.io/altstore-classic/how-to-install-altstore-windows

## 1. Set up your Windows PC (one time)
1. **Install iTunes** from the **Microsoft Store** (latest version).
   - *Note:* Per AltStore's current docs, **iCloud is no longer required** to install AltStore Classic on Windows.
2. **Download AltServer for Windows** from https://altstore.io/ .
3. Extract `AltInstaller.zip` and run `Setup.exe`.
4. Open the Windows Start search bar, type **AltServer**, and choose **Run as administrator**. Allow private network access if Windows Firewall asks. An AltServer icon will appear in your bottom-right taskbar tray.

## 2. Install AltStore on your iPhone (one time)
1. Plug your iPhone into your PC with a USB cable and unlock it. Tap **Trust** on your iPhone if asked.
2. Open **iTunes**, sign in with your Apple ID, select your iPhone, and turn on **Sync with this iPhone over Wi-Fi** (this lets AltStore refresh apps automatically without plugging in).
3. Click the **AltServer** icon in the Windows taskbar tray → **Install AltStore** → choose your iPhone.
4. Sign in with your Apple ID email and password (AltServer sends this only to Apple). Complete the two-factor code prompt.
5. Wait a few seconds for the notification that AltStore is installed. (Restart your iPhone if the AltStore icon doesn't appear right away.)
6. On your iPhone, go to **Settings › General › VPN & Device Management** (or *Profiles & Device Management*), tap your Apple ID, and tap **Trust**.
7. Turn on **Developer Mode**: go to **Settings › Privacy & Security › Developer Mode**, switch it **On**, and restart your iPhone when prompted.

## 3. Install Pill Case
1. On your **iPhone** (in Safari), open the latest Release on GitHub:
   https://github.com/Blackelixer/pill-case/releases
2. Tap **`PillCase.ipa`** to download it into your iPhone's **Files** app.
3. Open the **AltStore** app on your iPhone, go to the **My Apps** tab, and tap the **+** button in the top-left corner.
4. Pick **`PillCase.ipa`** from your Downloads folder.
5. Enter your Apple ID if AltStore asks, wait a few seconds, and **Pill Case** will appear on your Home Screen.

## 4. Keeping it active (every 7 days)
- Free Apple ID signing expires after **7 days** (and Apple allows up to **3 active sideloaded apps** at a time, including AltStore itself).
- Whenever **AltServer** is running on your Windows PC and your iPhone is on the same Wi-Fi network, AltStore can **refresh Pill Case automatically** in the background, or you can open AltStore → **My Apps** → tap **Refresh All**.
- Your meds, family profiles, shift times, and dose history stay saved on your phone across refreshes and updates.
