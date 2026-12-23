# Exam Feature — End-to-End (E2E) Manual Test Suite

**Branch:** `overhaul/main` (includes merged `origin/feature/topic_based_recommendation`)  
**Scope:** Exam Simulator Dashboard, Bookmarks Screen, Subject Exams & Multi-Criteria Filtering, Exam Attempt (Preview, Full, Pause/Resume, Custom Topic Practice), Exam Result & Retake, Cross-Screen Cache/State Sync, Topic-Based Recommendations (Exam → Short Notes), and Cross-Device Responsiveness.

---

## 1. Environment & Launch Setup
- Ensure `.env` has `API_BASE_URL=http://23.88.34.41/api`.
- **Android / iOS (recommended for full API testing without CORS issues):**
  ```powershell
  flutter run -d <device-id>
  ```
- **Chrome + Device Preview (for responsiveness checks):**
  ```powershell
  flutter run -d chrome --web-browser-flag="--disable-web-security" --web-browser-flag="--user-data-dir=C:\temp\chrome_dev"
  ```
- Log in with an active **Grade 12 Natural Science** (or **Social Science**, **Grade 6**, **Grade 8**) student account.

---

## 2. E2E Test Suites

### Suite A: Exam Simulator Dashboard (`ExamSimulatorScreen`)

#### TC-A01: Initial Load, Cache Hit & Pull-to-Refresh
1. Open the **Exam Simulator** tab for the first time after login.
2. Confirm welcome card shows your real name, grade, and stream (e.g., `Grade 12 Natural Science`).
3. Confirm banner exam card (if any) and **Exam Subjects** list render with progress rings, paper counts, and question counts.
4. Leave to another tab (e.g., Profile) and come back immediately → verify data renders instantly from `CacheManager` (`examDashboardCache`, 5-min TTL) without flashing a full loading skeleton.
5. Pull down to refresh → verify fresh `GET /api/national-exams/dashboard` runs and updates the banner and subject stats.

#### TC-A02: Stream / Grade Switch Cache Guard
1. Log in as a **Grade 12 Natural Science** student and open Exam Simulator.
2. Switch stream to **Social Science** in **Edit Profile** (or log into another account).
3. Return to **Exam Simulator** → verify stale Natural Science subjects are **rejected** by the `watchDashboard` guard (`expectedGradeLevel` + `expectedStream`) and fresh Social Science subjects load automatically.

---

### Suite B: Subject Exams & Multi-Criteria Filtering (`SubjectExamsScreen`)

#### TC-B01: Subject Paper List & Access Badges
1. Tap a subject (e.g., **Physics** or **Mathematics**) on Exam Simulator.
2. Confirm papers list with duration, question count, status (`Start Exam`, `Resume`, or `Review`), and access badges (`FREE`, `PREVIEW`, or `LOCKED`/`Unlock`).
3. Tap a **LOCKED** paper → verify purchase prompt opens instead of starting the exam.
4. Tap a **PREVIEW** paper → verify preview banner appears, no timer/submit runs, and tapping **View purchase options** returns cleanly.

#### TC-B02: Multi-Criteria Filtering (Grade / Year / Topic) & Related Notes Banner
1. Tap **Filter** on `SubjectExamsScreen`.
2. Select a **Curriculum Topic** (and optionally **Year** / **Grade**), then apply.
3. Confirm:
   - Active filter chips render below the header with individual remove `×` buttons and **Clear all**.
   - Banner **"Study Short Notes for \<Topic\>"** appears and opens the Related Short Notes bottom sheet.
   - Matching questions render from `GET /student/questions` with **Short Notes** and **Open Exam** actions.
   - Clearing filters restores the full exam paper list.

#### TC-B03: Bookmarking & Removing Bookmarks from Subject List
1. Tap the bookmark icon on an exam paper → icon fills orange, snackbar confirms.
2. Navigate to **Bookmarks** (top-right icon on Exam Simulator) → verify the paper appears immediately.
3. Remove the bookmark in **Bookmarks** → return to **Subject Exams** → confirm the paper's bookmark icon updates to unfilled **without** pulling to refresh.

---

### Suite C: Bookmarks Screen (`BookmarksScreen`)

#### TC-C01: Dynamic Stream / Grade Header
1. Open **Bookmarks** as a **Grade 12 Natural Science** student → confirm `NATURAL SCIENCE STREAM`.
2. Switch to **Social Science** → confirm `SOCIAL SCIENCE STREAM`.
3. Switch to **Grade 8** → confirm `GRADE 8`.

#### TC-C02: Status-Aware Action Buttons
1. Confirm each bookmarked exam shows the live action button:
   - Not started → orange **`Start Exam`**
   - In progress / paused → blue **`Resume`**
   - Submitted → neutral **`Review`**
2. Open a bookmarked exam, answer a question, leave/submit it, return to **Bookmarks** → verify the button updates automatically.

---

### Suite D: Cross-Screen State Sync (Start → Pause → Resume → Submit → Retake)

#### TC-D01: Start → Answer → Leave → Verify Banner, Subject & Bookmarks Sync
1. Bookmark an unstarted exam (e.g., **English 2024**) on `SubjectExamsScreen`.
2. Start the exam (`Start Exam`), answer **3 questions**, flag **1 question**.
3. Tap Back → confirm **Leave Exam?** dialog → tap **Leave**.
4. **Without pulling to refresh**, check all 3 screens:
   - **Exam Simulator banner:** updates to **`Resume Exam`** / progress badge (e.g., `Q 3/...`).
   - **Subject Exams list:** paper shows `In Progress` and blue **`Resume`** button.
   - **Bookmarks:** same paper shows blue **`Resume`** button.

#### TC-D02: Pause & Resume Timer Sync
1. Resume the exam → confirm previously answered questions, flags, and last visited question index are restored.
2. Tap **Pause** → confirm **Exam Paused** dialog appears and server timer pauses.
3. Tap **Resume Exam** → verify timer resumes ticking cleanly.

#### TC-D03: Submit → Result → Retake Sync
1. Tap **Next Question** until the last question → tap **Submit Exam** → confirm dialog → **Submit**.
2. Verify redirect to **Results** screen (`NationalExamResultScreen`) showing score, accuracy %, Total/Correct/Wrong counts, and Question Breakdown with explanations.
3. Return to **Exam Simulator**, **Subject Exams**, and **Bookmarks** → confirm all show **Completed / Review** status without manual refresh.
4. Open **Review** → tap **Retake** → confirm **Start Fresh** → verify fresh attempt starts with cleared answers and reset timer; leaving/returning shows **Resume** / **In Progress** again.

---

### Suite E: Topic-Based Recommendations (Exam → Short Notes)

#### TC-E01: Inside Exam Attempt (`ExamQuestionRelatedNotesCard`)
1. Open an exam whose questions carry `topicId` / `topicName`.
2. Scroll below options → confirm **Topic: \<Name\>** card lists related Short Notes (or *"No related short notes found for this topic yet."* if unlinked).
3. Tap a related Short Note → study it → press Back → verify you return to the **exact same question index** with selected answers preserved.

#### TC-E02: Inside Exam Result (`NationalExamResultScreen`)
1. On **Results**, verify **Related Short Notes by Topic** chips appear (missed topics highlighted in warm orange first).
2. Tap a topic chip → verify bottom sheet opens with matching notes (or fallback **Browse Subject Notes** button).
3. Tap **Study Short Note** on an individual breakdown question card → verify matching notes load for that question's topic.

#### TC-E03: Custom Filtered Topic Exam (`POST /student/custom-exams/start`, `/submit`, `/history`)
1. Confirm starting a custom topic exam launches `NationalExamAttemptScreen` without pause/save-progress errors (`!_isCustomExam`).
2. Submit the custom exam → verify grading renders properly on `NationalExamResultScreen` with **Retake** hidden (custom exams are single-run).
3. Confirm `GET /api/student/custom-exams/history` returns the completed attempt (via `TopicAlignmentService.getCustomExamHistory`).

---

## 3. Responsiveness Matrix (Chrome Device Preview)

Verify all 5 screens (`ExamSimulatorScreen`, `BookmarksScreen`, `SubjectExamsScreen`, `NationalExamAttemptScreen`, `NationalExamResultScreen`) with zero overflows or clipped controls:

| Viewport | Logical Size | Key Checks |
|---|---|---|
| Compact Phone | `320 × 568` | Result header metadata wraps cleanly; exam card title + access badge + bookmark + CTA fit; timer & Pause/Flag pills don't overlap. |
| Small Phone | `375 × 667` | Banner card, subject cards, palette 5-column grid, and sticky Retake/Done buttons fit comfortably. |
| Standard Phone | `390 × 844` | Baseline reference spacing and typography. |
| Landscape | `667 × 375` | All 5 screens scroll smoothly; frosted status bar blur on Exam Simulator works cleanly. |
| Tablet | `768 × 1024` / `1024 × 1366` | Cards, option rows, and breakdown items remain readable and well-spaced. |
| Text Scale | `2.0x` on `375 × 667` | Result header wraps cleanly; filter chips and recommendation cards do not overflow. |

---

## 4. Sign-Off Table

| Suite | Status (`PASS` / `FAIL` / `BLOCKED`) | Notes |
|---|---|---|
| A. Exam Simulator Dashboard & Cache | | |
| B. Subject Exams, Filter & Bookmarks | | |
| C. Bookmarks Dynamic Header & Sync | | |
| D. Start / Pause / Resume / Submit / Retake Sync | | |
| E. Topic-Based Recommendations (Exam → Notes) | | |
| F. Responsiveness Matrix | | |
