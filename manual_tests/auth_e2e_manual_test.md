# Authentication Feature — End-to-End (E2E) Manual Test Suite

**Branch:** `overhaul/main`  
**Scope:** Splash connectivity gate, Onboarding, Registration, Academic Selection (Grade & Stream), Login, Google Sign-In, Password Recovery (Forgot Password → OTP → Reset Password), Session Restoration, Token Refresh & Session Expiry, Logout, and Cross-Device Responsiveness.

---

## 1. Environment & Launch Setup

### 1.1 Environment File (`.env`)
Confirm `.env` exists at the repository root and contains:
```env
API_BASE_URL=http://23.88.34.41/api
GOOGLE_WEB_CLIENT_ID=<valid-web-oauth-client-id>
```

### 1.2 Launch Commands

#### Chrome + Device Preview (Responsiveness & Web UI Flows)
```powershell
flutter run -d chrome --web-browser-flag="--disable-web-security"
```
1. After Chrome opens, open **Flutter DevTools** using the URL printed in the terminal (or your IDE's DevTools button).
2. Enable **Device Preview** in DevTools so you can switch viewport presets, orientation, and system text scale live.
3. For browser **Network / Storage** checks, open Chrome DevTools (`F12`):
   - **Network** tab: inspect requests to `http://23.88.34.41/api/...` and toggle **Offline** mode.
   - **Application → Local Storage** (`flutter.*` keys): inspect persisted tokens and flags if running on web, or clear site data to simulate a fresh install.

#### Android Device / Emulator (Recommended for Google Sign-In)
```powershell
flutter run -d <android-device-id>
```
> **Note:** Google Sign-In requires an Android build matching the registered `applicationId` + signing SHA-1 for `GOOGLE_WEB_CLIENT_ID` (Chrome web lacks the Android credential exchange unless separately configured for Web).

---

## 2. Clean State / Fresh Install Checklist
Before starting **Suite A**:
- **Chrome:** Chrome DevTools → **Application** → **Storage** → **Clear site data** → reload page (`R` in Flutter terminal for Hot Restart).
- **Android:** App Info → **Clear Storage / Clear Data** (or uninstall & reinstall).
- **Test Email Account:** Use a unique email address you can access or inspect in backend logs/inbox for OTP delivery (e.g., `qa.student+<timestamp>@example.com`), plus one already-registered email for Login / Forgot Password tests.

---

## 3. E2E Test Suites

### Suite A: Splash Health Check & Cold-Start Connectivity Gate

#### TC-A01: Server Offline on Cold Start → Retry Prompt → Recovery
- **Preconditions:** Network set to **Offline** (Chrome DevTools Network = Offline, or Airplane mode on Android).
- **Steps:**
  1. Launch / Hot Restart (`R`) the app on `/` (`SplashScreen`).
  2. Wait for the ~1s splash animation + `/health` timeout/connection failure (up to ~8s).
- **Expected Results:**
  - Loading bar progresses to **33%** (`CONNECTING (33%)...`) and **pauses** while waiting for the server check.
  - If the server is unreachable, the bar stays paused at 33% and the status label switches directly to the minimal **`Try again`** text with a **reload icon** (`Icons.refresh_rounded`) — no heavy error card or full-screen redraw.
  - The app does **not** navigate away from Splash to Onboarding, Login, or Dashboard.
  3. Restore **Online** connectivity and tap **`Try again`** (or the reload icon).
  4. Wait for the health check to succeed.
- **Expected Results:**
  - The logo hero stays completely visible (does **not** fade out/redraw on retry).
  - Progress bar resumes cleanly from `33%` → `66%` (`LOADING (...)`) → `100%` (`READY`).
  - App navigates automatically to `/onboarding` (fresh install) or the resolved target route.

---

### Suite B: Introductory Onboarding Flow

#### TC-B01: 3-Slide Walkthrough, Back Navigation & Copy Check
- **Preconditions:** Fresh install (`hasSeenOnboarding` unset), landed on `/onboarding`.
- **Steps:**
  1. Inspect **Slide 1**:
     - Verify title: `Excel in Your Exams`.
     - Verify description references `Grade 6, 8 & 12` (not only Grade 6 to 8).
     - Verify top-right `Skip` button is visible and top-left back arrow is **not** visible.
     - Verify pagination dot 1 is active and bottom CTA reads `Next`.
  2. Tap `Next` to advance to **Slide 2** (`Learn at Your Pace`).
     - Verify top-left back arrow (`Icons.arrow_back_rounded`) is now visible.
     - Tap the back arrow and confirm return to Slide 1.
     - Tap `Next` twice (or swipe left) to reach **Slide 3** (`Track Your Progress`).
  3. Inspect **Slide 3**:
     - Verify `Skip` is **hidden** on the last slide.
     - Verify bottom CTA reads `Get Started`.
  4. Tap `Get Started`.
- **Expected Results:**
  - `hasSeenOnboarding` is saved as `true` in local storage.
  - App navigates to `/register` (`Create your account`).

#### TC-B02: Skip Onboarding Shortcut & Persistence Across Restart
- **Preconditions:** Fresh install at `/onboarding` (Slide 1 or Slide 2).
- **Steps:**
  1. Tap `Skip` on Slide 1.
  2. Verify navigation to `/register`.
  3. Trigger a full Hot Restart (`R`) without logging in or registering.
- **Expected Results:**
  - Splash pings `GET /api/health` (`200 OK`) and skips Onboarding, routing directly to `/register`.

---

### Suite C: Registration & Field Validation Flow

#### TC-C01: Empty & Invalid Input Validation
- **Preconditions:** On `/register` (`Create your account`).
- **Steps:**
  1. Tap `Sign Up` with all fields empty.
  2. Enter `Full Name`: `A` → tap `Sign Up`.
  3. Enter `Full Name`: `Student 123` → tap `Sign Up`.
  4. Enter `Full Name`: `Abel Abebe` (also test non-Latin/Ethiopic script such as `አቤል አበበ`).
  5. Enter `Email Address`: `not-an-email` → tap `Sign Up`.
  6. Enter `Password` with:
     - `short1` (< 8 chars) → check error.
     - `onlyletters` (no digits) → check error.
     - `12345678` (no letters) → check error.
  7. Tap the eye icon in the password field.
- **Expected Results:**
  - Empty errors: `Please enter your full name`, `Please enter your email`, `Please enter a password`.
  - Short name: `Name must be at least 2 characters`; numeric name: `Name should only contain letters and spaces`; Ethiopic/Unicode letters (`አቤል አበበ`) are **accepted**.
  - Invalid email: `Please enter a valid email address`.
  - Password errors match: `Password must be at least 8 characters`, `Password must contain at least one letter`, `Password must contain at least one number`.
  - Eye icon toggles password masking on/off cleanly.

#### TC-C02: Successful Registration & Input Sanitization
- **Preconditions:** On `/register`, using a new email not yet registered on the backend.
- **Steps:**
  1. Enter `Full Name`: `"  Abel   Abebe  "` (extra leading/trailing/middle spaces).
  2. Enter `Email Address`: `"  New.Student@Example.COM  "` (mixed case + spaces).
  3. Enter `Password`: `"Password123"`.
  4. Tap `Sign Up`.
- **Expected Results:**
  - Button shows loading spinner while `POST /api/auth/register` is in flight; `Login` footer link is non-tappable during loading.
  - Request payload sends trimmed/collapsed name (`"Abel Abebe"`) and trimmed/lowercased email (`"new.student@example.com"`).
  - Response `200/201` returns `token`, `refreshToken`, and `profile`.
  - Success SnackBar `Account Created` (`Welcome, Abel Abebe! Please select your grade level to continue.`) appears.
  - App navigates to `/grade-selection` (`GradeSelectionScreen`) **without** requiring a manual login afterward.

#### TC-C03: Duplicate Email Registration Handling
- **Steps:** Submit `/register` using an email already registered in the backend.
- **Expected Results:** Error SnackBar shows the backend's user-facing conflict message (e.g., email already exists) and stays on `/register`.

---

### Suite D: Academic Profile Selection (Grade & Stream)

#### TC-D01: Dynamic Grade Steps (Grade 6 / Grade 8 vs Grade 12)
- **Preconditions:** On `/grade-selection` (`Step 1`).
- **Steps:**
  1. Verify initial default state:
     - Top badge & header show `STEP 1 OF 2` and `50% completed`.
     - Progress bar is at 50%.
     - `Grade 12` card is highlighted in orange and CTA reads `Continue`.
  2. Tap `Grade 6`.
     - Confirm header dynamically switches to `STEP 1 OF 1` and `100% completed`.
     - Confirm CTA switches to `Enter Dashboard`.
  3. Tap `Grade 8`.
     - Confirm `STEP 1 OF 1`, `100% completed`, CTA = `Enter Dashboard`.
  4. Tap `Grade 12` again.
     - Confirm `STEP 1 OF 2`, `50% completed`, CTA = `Continue`.
- **Expected Results:** Step count, percentage bar, and CTA label react immediately to grade selection.

#### TC-D02: Grade 12 Stream Selection & Direct Dashboard Entry (No Forced Re-Login)
- **Preconditions:** Continuing from **TC-C02** / **TC-D01** on `/grade-selection`.
- **Steps:**
  1. Select `Grade 12` and tap `Continue`.
  2. Verify Step 2 renders:
     - Header: `STEP 2 OF 2`, `100% completed`.
     - Title: `Select your stream`, subtitle: `Grade 12 academic track`.
     - Both `Natural Science` and `Social Science` cards show career subtitle + subject chips.
     - Top-left back button returns to Step 1 when tapped; tap `Continue` to return to Step 2.
  3. Select `Natural Science` (or `Social Science`) and tap `Enter Dashboard`.
- **Expected Results:**
  - `POST /api/auth/onboarding` sends `{"gradeLevel": 12, "stream": "NATURAL"}` (or `"SOCIAL"`) with the active `Bearer` token.
  - Response updates cached `authUser` and sets `hasSelectedGrade = true`.
  - Success SnackBar `You're All Set` (`Account setup completed! Welcome to Kuta Learning.`) appears.
  - App navigates **directly** to the Grade 12 Dashboard (`/grade-12-matric-exam`) while keeping the authenticated session active (does **not** log the user out to `/login`).

#### TC-D03: Session Persistence Across App Restart After Setup
- **Steps:** Perform a Hot Restart (`R`) right after landing on the dashboard from TC-D02.
- **Expected Results:**
  - Splash runs `GET /api/health` and `AuthCheckRequested` (`GET /api/auth/me`).
  - Both `authToken` and `hasSelectedGrade` are valid → app routes straight to `/grade-12-matric-exam`.

---

### Suite E: Logout & Email/Password Login Flow

#### TC-E01: Manual Logout from Profile
- **Preconditions:** Logged in on Dashboard.
- **Steps:**
  1. Open the **Profile** tab in the bottom navigation bar.
  2. Tap the red **Logout** button.
- **Expected Results:**
  - `authToken`, `authRefreshToken`, `authUser`, `hasSelectedGrade`, `hasSeenWelcomeSnackbar`, and `CacheManager` caches are cleared.
  - SnackBar `Goodbye` (`You have been logged out successfully.`) displays.
  - App redirects to `/login`.
  - Verify performing a Hot Restart (`R`) routes to `/register` (since `hasSeenOnboarding = true` and no `authToken` exists).

#### TC-E02: Login Validation & Bad Credentials Error
- **Preconditions:** On `/login` (`Welcome Back`).
- **Steps:**
  1. Tap `Login` with empty fields → verify inline errors (`Please enter your email`, `Please enter your password`).
  2. Enter invalid email `abc@def` → verify `Please enter a valid email address`.
  3. Enter short password `1234` → verify `Password must be at least 8 characters`.
  4. Enter a valid email + wrong password → tap `Login`.
- **Expected Results:**
  - `POST /api/auth/login` returns `401`.
  - Error SnackBar displays server error message (e.g., invalid credentials).
  - User remains on `/login`.

#### TC-E03: Successful Login & Unfinished Onboarding Resume
- **Preconditions:** On `/login`.
- **Steps:**
  1. Enter registered email with surrounding spaces/uppercase (e.g., `"  New.Student@Example.COM  "`) and valid password.
  2. Press keyboard `Done` or tap `Login`.
- **Expected Results:**
  - Request trims & lowercases email before calling `POST /api/auth/login`.
  - During loading, spinner replaces `Login` text and `Forgot Password?` / `Sign up for free` links are locked.
  - **If `onboardingCompleted == true`:** Navigates directly to `/grade-12-matric-exam` (or `/kg-home` if KG).
  - **If `onboardingCompleted == false`:** Navigates to `/grade-selection` to finish grade/stream setup.

---

### Suite F: Google Sign-In Flow (Android Device / Configured Environment)

#### TC-F01: Google Sign-In Cancellation
- **Preconditions:** Logged out, on `/login` or `/register` on Android.
- **Steps:**
  1. Tap `Sign in with Google` (or `Sign up with Google`).
  2. Dismiss/cancel the Google account picker dialog.
- **Expected Results:**
  - Error SnackBar shows `Google sign-in was cancelled.`
  - Loading state stops cleanly; user stays on Login/Register and can retry.

#### TC-F02: Successful Google Sign-In (New vs Existing User)
- **Steps:**
  1. Tap `Sign in with Google` and choose a Google account.
- **Expected Results:**
  - App sends `POST /api/auth/google` with `{"idToken": "..."}`.
  - Tokens & user profile are persisted (`authToken`, `authRefreshToken`, `authUser`, `hasSelectedGrade`).
  - Existing user (`onboardingCompleted == true`) → navigates to Dashboard.
  - New Google user (`onboardingCompleted == false`) → navigates to `/grade-selection`; after selecting grade/stream, enters Dashboard directly (not logged back out).
  - Later tapping **Logout** signs out both local storage and `GoogleSignIn.instance` so the next Google tap shows the account picker again.

---

### Suite G: Password Recovery E2E Flow (Forgot Password → OTP → Reset Password)

#### TC-G01: Request Reset Code (Forgot Password)
- **Preconditions:** On `/login`.
- **Steps:**
  1. Tap `Forgot Password?`.
  2. Verify title `Forgot Password?`, prompt `No worries! Enter your email address and we'll send you instructions to reset your password.`, and copyright `© 2026 Kuta Learning. All rights reserved.`.
  3. Test validation with empty and invalid email (`bad@email`).
  4. Enter a registered email (`"  Student@Example.COM  "`) and tap `Send Instructions`.
- **Expected Results:**
  - `POST /api/auth/forgot-password` receives trimmed, lowercased email.
  - SnackBar `Check Your Inbox` appears.
  - Navigates to `/verify-otp?email=...`.

#### TC-G02: 6-Digit OTP Input, Backspace, Paste, Resend Timer & Verification
- **Preconditions:** On `/verify-otp` (`Enter Verification Code`) with the target email shown in blue.
- **Steps:**
  1. Observe initial 60-second resend timer (`Didn't get code? Resend in 00:60`) counting down; confirm resend action is inactive until `00:00`.
  2. Type digits `1`, `2`, `3` into boxes 1–3 → verify focus auto-advances.
  3. Press Backspace on an empty box → verify focus moves back and clears previous box.
  4. Overwrite an already-filled box with a single new digit → verify digit replaces cleanly without breaking or triggering paste logic.
  5. Test wrong OTP `000000`:
     - Verify `Verify Code` activates when 6 digits are filled (and auto-submits on the 6th digit).
     - Expect error SnackBar from `POST /api/auth/verify-otp` (`Invalid or expired verification code.`).
  6. Test pasting a full 6-digit code from clipboard into Box 1 (when timer reaches `00:00`, optionally tap `Resend Code` first and use the fresh OTP).
- **Expected Results:**
  - Pasting 6 digits populates all 6 boxes cleanly and calls `POST /api/auth/verify-otp` with `{"email": ..., "otp": ..., "type": "FORGOT_PASSWORD"}`.
  - Success SnackBar `Verified` appears and navigates to `/reset-password?email=...&token=<resetToken>`.

#### TC-G03: Create New Password & End-to-End Re-Login
- **Preconditions:** On `/reset-password` (`Create New Password`).
- **Steps:**
  1. Enter `New Password`: `onlyletters`, `Confirm Password`: `onlyletters` → tap `Reset Password`.
     - Verify error: `Password must contain at least one number`.
  2. Enter `New Password`: `NewPass123`, `Confirm Password`: `Different1` → tap `Reset Password`.
     - Verify error: `Passwords do not match`.
  3. Enter matching strong password `NewPass123` in both fields and tap `Reset Password`.
- **Expected Results:**
  - `POST /api/auth/reset-password` sends `email`, `resetToken`, and `password`.
  - SnackBar `Password Updated` appears and app navigates to `/login`.
  - **Verification:** Attempt login with the **old** password (must fail with 401), then log in with **`NewPass123`** (must succeed and open the Dashboard).

---

### Suite H: Silent Token Refresh & Session Expiry Handling

#### TC-H01: Silent Refresh on Expired Access Token (`401`)
- **Preconditions:** Logged in with a valid `authRefreshToken`, and an expired/corrupted `authToken` (can be simulated by modifying `auth_token` to an invalid string in browser Local Storage without clearing `auth_refresh_token`, or letting the access JWT expire).
- **Steps:**
  1. Navigate to a protected screen or pull-to-refresh Profile/Exams (`GET /api/auth/me` or dashboard request).
- **Expected Results:**
  - `AuthInterceptor` catches the `401`, calls `POST /api/auth/refresh-token`, updates stored `authToken` (and `authRefreshToken` if rotated), and transparently retries the original request so the UI succeeds with zero interruption.

#### TC-H02: Forced Logout on Invalid Refresh Token
- **Preconditions:** Both `auth_token` and `auth_refresh_token` are expired/invalidated in storage (leaving `auth_user` intact to simulate sudden server revocation).
- **Steps:**
  1. Trigger any authenticated API request (e.g., open Profile or refresh Exams).
- **Expected Results:**
  - `POST /api/auth/refresh-token` fails.
  - `AuthInterceptor` clears `authToken`, `authRefreshToken`, `authUser`, and `hasSelectedGrade`, and triggers `onSessionExpired` → `AuthBloc(SessionExpired())`.
  - `KutaApp` automatically redirects to `/login` and shows the **Session Expired** error SnackBar (`Your session expired. Please log in again.`).

---

## 4. Responsiveness & Accessibility Matrix (Chrome Device Preview)

Verify **every screen below** across all 5 configurations with **zero yellow/black overflow stripes**, clipped buttons, or unreachable controls:

| Viewport / Setting | Size / Scale | Key Checks |
|---|---|---|
| Compact Phone | `320 x 568` | Onboarding fits **without** vertical scroll; OTP 6 boxes fit cleanly on one row; Splash retry card & Login/Register forms have full margin. |
| Small Portrait Phone | `375 x 667` (iPhone SE) | Onboarding Slide 1–3 fit **without scrolling**; `Next` / `Get Started` above bottom edge. |
| Standard Phone + Keyboard | `390 x 844` + virtual keyboard open | Login, Register, Forgot Password, OTP, Reset Password scroll smoothly so active field and primary CTA stay reachable. |
| Landscape Phone | `667 x 375` | Splash, Onboarding (uses scroll fallback), and Auth cards scroll smoothly with no clipped header/footer. |
| Tablet | `768 x 1024` (iPad) | Onboarding artwork capped (not oversized edge-to-edge); Auth form cards centered and max-width constrained (~460–560 dp); subtle typography upscale. |
| Accessibility Text Scale | `2.0x` text scale on `375 x 667` & `320 x 568` | All auth screens, Splash (normal + `Server Unreachable`), Onboarding (scroll fallback), and Grade Selection remain legible and overflow-free. |

### Sign-Off Summary Table

| Suite | Status (`PASS` / `FAIL` / `BLOCKED`) | Notes / Environment |
|---|---|---|
| A. Splash Health & Retry | | |
| B. Onboarding Walkthrough | | |
| C. Registration & Validation | | |
| D. Grade & Stream Selection | | |
| E. Logout & Login Flow | | |
| F. Google Sign-In | | |
| G. Forgot → OTP → Reset Password | | |
| H. Refresh Token & Session Expiry | | |
| I. Responsiveness Matrix | | |
