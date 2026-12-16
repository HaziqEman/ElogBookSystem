# Smart eLogBook — User Acceptance Test (UAT), Questionnaire & User Guide

---

# Part 1: User Acceptance Test (UAT) Checklist

**Tester Name:** _______________________  
**Date:** _______________________  
**Platform Tested:** [ ] Web (Browser) &nbsp; [ ] Mobile (iOS / Android)

## 1. Account Registration & Sign In

| ID | Feature | What to Do | What Should Happen | Pass / Fail |
|---|---|---|---|---|
| **UAT-01** | Student Registration (Step 1) | Open **Create account**, choose **Student**, fill in your name, email, password, matric number, phone, course, and pick your lecturer. Tap **Next**. | Moves smoothly to Step 2. Progress tracker updates as you fill each part. | [ ] Pass / [ ] Fail |
| **UAT-02** | Workplace & Internship Dates (Step 2) | Fill in company name, address, phone, and email. Pick your **Internship start date**, set **Total weeks** (e.g. `14` or `16`), and tap your **Working days** (e.g. Mon–Fri or Mon–Sat). Tap **Create account**. | Account is created, you are logged in straight to the Dashboard, and your weeks & working days are saved. | [ ] Pass / [ ] Fail |
| **UAT-03** | Optional Industry Supervisor | Register again without filling in the **Industry supervisor** section (leave it blank or click **Hide**). | Account is still created normally with no error. | [ ] Pass / [ ] Fail |
| **UAT-04** | Sign In | Sign out, then sign back in using your email (even with uppercase letters) and password. | Signs in and opens your Dashboard. Wrong password shows a simple, clear error message. | [ ] Pass / [ ] Fail |

## 2. Dashboard, Attendance & Daily Brief

| ID | Feature | What to Do | What Should Happen | Pass / Fail |
|---|---|---|---|---|
| **UAT-05** | Clock In (On-Site) | Select **On-site** and tap **Clock In**. Allow location if asked. | Light-green success card pops up for 2 seconds with a chime sound. Button switches to **Clock out** and the timer starts counting live. | [ ] Pass / [ ] Fail |
| **UAT-06** | Clock In (Work From Home) | Select **WFH** and tap **Clock In**. | Clocks in without asking for GPS location and shows WFH status. | [ ] Pass / [ ] Fail |
| **UAT-07** | Clock Out | Tap **Clock out** after clocking in. | Light-green success card appears. Dashboard and Attendance card both turn green (**Shift completed**) and match each other. | [ ] Pass / [ ] Fail |
| **UAT-08** | Submit Day Off / MC | Tap **Day Off / MC**, choose MC or Leave, pick a date, attach a photo/PDF (for MC), and save. | Success card appears and the leave shows up in your Attendance records. | [ ] Pass / [ ] Fail |
| **UAT-09** | Daily Brief Floating Button | Drag the floating blue checklist button to the other side of the screen, then tap it. | Drags smoothly like iPhone AssistiveTouch and snaps neatly to the edge. Tapping opens your Daily Brief tasks and missing days. | [ ] Pass / [ ] Fail |

## 3. Daily Logbook, AI Help & PDF Export

| ID | Feature | What to Do | What Should Happen | Pass / Fail |
|---|---|---|---|---|
| **UAT-10** | Write a New Logbook Entry | Open **Logbook**, tap a day card to pop it up, tap again to open details, write your daily activity, attach a photo or PDF, and tap **Submit**. | Sheet closes right away, entry appears on the card, and the light-green **Entry Saved** card pops up with sound. | [ ] Pass / [ ] Fail |
| **UAT-11** | Edit an Existing Entry | Tap a saved day card -> **Edit entry**, change the text, and tap **Update Entry**. | Pager closes, the updated text shows right away on the card, and the **Entry Updated** card appears. | [ ] Pass / [ ] Fail |
| **UAT-12** | AI Help — Plain Paragraph | Write short unnumbered notes (e.g. `fixed login bug, tested on phone`), attach a screenshot, tick the AI permission box, and tap **AI Help**. | Writes 1–3 natural paragraphs (no numbers/bullets), mentions what the screenshot actually shows, uses your role/company naturally, and does not start with *"Today"* or *"I worked on"*. | [ ] Pass / [ ] Fail |
| **UAT-13** | AI Help — Numbered List | Type numbered notes (`1. fixed login bug` on line 1, `2. tested on phone` on line 2) and tap **AI Help**. | Keeps your exact numbered order (`1.`, `2.`) and expands each item cleanly without making up fake details. | [ ] Pass / [ ] Fail |
| **UAT-14** | Guided Entry & Merge Calendar | Inside the logbook form, try **Guided entry** (answer the step-by-step prompts) and **Merge Calendar** (pull notes/photos from that day's calendar). | Builds a clean draft from your answers or merges that day's calendar notes and images into your entry. | [ ] Pass / [ ] Fail |
| **UAT-15** | Change Working Days | In **Logbook**, tap **Edit** on your weekly schedule, tick/untick a day, and tap **Save**. | Updates immediately without the screen flashing into a loading skeleton, and shows **Schedule Saved**. | [ ] Pass / [ ] Fail |
| **UAT-16** | Export Logbook PDF | Tap **Export PDF**, select your university (or add a new one with logo), preview, and export. | Generates and opens/downloads the full logbook PDF and shows **PDF Exported**. | [ ] Pass / [ ] Fail |

## 4. Calendar (Month, Week & Strip)

| ID | Feature | What to Do | What Should Happen | Pass / Fail |
|---|---|---|---|---|
| **UAT-17** | Add a Calendar Note | Open **Calendar** (Strip view), tap **+ Add**, choose **Note**, type a title/details, attach a photo, and tap **Save**. | Start time defaults to your current time (+1 hour end time). Photo shows a clean **Pending** preview before saving. Note saves immediately and shows **Note Saved**. | [ ] Pass / [ ] Fail |
| **UAT-18** | Note Sync Across Views | Switch from **Strip** to **Week** and **Month** view for that same date. | Your saved notes appear neatly as bullet points inside the Month and Week notes card. | [ ] Pass / [ ] Fail |
| **UAT-19** | Overlap Rules | Add two **Notes** at the same time, then add two **Tasks** at the same time. | Notes do not show an overlap warning; overlapping Tasks show the overlap indicator. | [ ] Pass / [ ] Fail |

## 5. Messages (Lecturer & Company Supervisor)

| ID | Feature | What to Do | What Should Happen | Pass / Fail |
|---|---|---|---|---|
| **UAT-20** | Switch Between Contacts | Open **Messages** and tap the contact name in the top header. | Switches cleanly between your **Lecturer** and **Company Supervisor** chat and opens at the newest message at the bottom. | [ ] Pass / [ ] Fail |
| **UAT-21** | Send Photos, Camera & Files | Tap the attach icon, pick multiple photos (or take a photo / pick a PDF), add a caption, and send. | Opens a WhatsApp-style preview before sending. Sent photos appear in a clean collage grid, open full-screen when tapped, and stay cached so they don't reload every time. | [ ] Pass / [ ] Fail |
| **UAT-22** | Live Messages & Keyboard | Send a message from another device/browser. Also tap the chat box to open the keyboard, then tap the chat area outside the keyboard. | New messages arrive live without refreshing, chat stays visible above the keyboard, and tapping outside hides the keyboard smoothly. | [ ] Pass / [ ] Fail |
| **UAT-23** | Scroll Older Chat & Reply | Scroll up smoothly through older messages, then swipe right on a message to reply. | Older messages load smoothly without accidentally triggering swipe-to-reply. | [ ] Pass / [ ] Fail |

## 6. Profile, Photos & Notifications

| ID | Feature | What to Do | What Should Happen | Pass / Fail |
|---|---|---|---|---|
| **UAT-24** | View Profile & Memories | Tap your profile avatar to open **Profile**. Check your details, company info, and **Memories / Attachments**. | Shows your real registration details, company info, and all photos you uploaded in one gallery (no social "@" handle or Follow button). | [ ] Pass / [ ] Fail |
| **UAT-25** | Change Profile & Cover Photo | Update your profile photo and background cover photo. Visit all 5 tabs in mobile (and student/lecturer/supervisor on web). | Shows **Photo Updated** success card. Your new profile photo appears on every mobile tab and non-admin web portal (not shown on Admin). | [ ] Pass / [ ] Fail |
| **UAT-26** | Notifications Screen | Tap the **Bell** icon on the Dashboard. Tap **Mark all**, or swipe a notification to dismiss it. | Opens a clean white list grouped by **Today**, **Yesterday**, and older dates with pastel icons, timestamps, and unread dots. **Mark all** clears unread dots. | [ ] Pass / [ ] Fail |

## 7. Error Handling & Offline Experience

| ID | Feature | What to Do | What Should Happen | Pass / Fail |
|---|---|---|---|---|
| **UAT-27** | Offline / Network Error | Turn off Wi-Fi/internet and try saving a logbook entry or note. | A dark frosted popup appears with a red animated **X**, a short easy message (e.g. *"No internet connection. Check your network and try again."* — no ugly code or website links), and **Close** / **Retry** buttons. | [ ] Pass / [ ] Fail |
| **UAT-28** | Retry Action | Turn internet back on and tap **Retry** on the error popup. | Retries the save automatically and shows the green success card once saved. | [ ] Pass / [ ] Fail |

### Sign-Off Summary
- **Total Passed:** ____ / 28  
- **Total Failed:** ____ / 28  
- **Notes / Issues Found:** ____________________________________________________________________

---

# Part 2: User Feedback Questionnaire (Post-UAT)

**Instructions:** Please rate each statement from **1 to 5** after trying the Smart eLogBook app.  
**Scale:** `1 = Strongly Disagree` | `2 = Disagree` | `3 = Neutral` | `4 = Agree` | `5 = Strongly Agree`

### Section A: Respondent Details
- **Role:** [ ] Student &nbsp; [ ] Lecturer &nbsp; [ ] Company Supervisor &nbsp; [ ] Admin
- **Device Used:** [ ] Web Browser &nbsp; [ ] iPhone (iOS) &nbsp; [ ] Android Phone

### Section B: Ease of Use & Registration
| No. | Statement | 1 | 2 | 3 | 4 | 5 |
|---|---|---|---|---|---|---|
| 1 | Creating an account and filling in my internship details (company, dates, working days) was easy to follow. | [ ] | [ ] | [ ] | [ ] | [ ] |
| 2 | Moving between tabs (Dashboard, Logbook, Calendar, Attendance, Messages) feels clear and natural. | [ ] | [ ] | [ ] | [ ] | [ ] |
| 3 | The text, buttons, and icons are easy to read and tap on my screen. | [ ] | [ ] | [ ] | [ ] | [ ] |

### Section C: Daily Logbook & AI Help
| No. | Statement | 1 | 2 | 3 | 4 | 5 |
|---|---|---|---|---|---|---|
| 4 | Writing, editing, and attaching photos or PDFs to my daily logbook is simple and fast. | [ ] | [ ] | [ ] | [ ] | [ ] |
| 5 | **AI Help** creates natural, accurate drafts using my notes and attached files without making things up. | [ ] | [ ] | [ ] | [ ] | [ ] |
| 6 | **Guided Entry** and **Merge Calendar** save me time when writing my daily entries. | [ ] | [ ] | [ ] | [ ] | [ ] |
| 7 | Exporting my full logbook as a university PDF is easy and produces a neat report. | [ ] | [ ] | [ ] | [ ] | [ ] |

### Section D: Attendance, Calendar & Messaging
| No. | Statement | 1 | 2 | 3 | 4 | 5 |
|---|---|---|---|---|---|---|
| 8 | Clocking in/out (On-site or WFH) and submitting Day Off / MC is straightforward. | [ ] | [ ] | [ ] | [ ] | [ ] |
| 9 | The Calendar (Month, Week, Strip) helps me keep track of my daily notes and tasks. | [ ] | [ ] | [ ] | [ ] | [ ] |
| 10 | Chatting and sharing photos/files with my lecturer and supervisor feels smooth and responsive. | [ ] | [ ] | [ ] | [ ] | [ ] |

### Section E: Design, Feedback & Overall Experience
| No. | Statement | 1 | 2 | 3 | 4 | 5 |
|---|---|---|---|---|---|---|
| 11 | The success popups, notifications, and error messages are clear and easy to understand. | [ ] | [ ] | [ ] | [ ] | [ ] |
| 12 | The app feels smooth, modern, and quick to respond when I save or update data. | [ ] | [ ] | [ ] | [ ] | [ ] |
| 13 | Overall, I am satisfied with Smart eLogBook and would use it for my internship. | [ ] | [ ] | [ ] | [ ] | [ ] |

### Section F: Short Open Questions
14. **What feature did you like the most?**  
    ________________________________________________________________________
15. **Did you find anything confusing or difficult to use?**  
    ________________________________________________________________________
16. **Any suggestions to make the app even better?**  
    ________________________________________________________________________

---

# Part 3: User Guideline — How to Use Smart eLogBook

## 1. Create Your Account & Sign In
1. Open the app (or website) and tap **Create account**.
2. **Step 1 — Your Details:** Enter your full name, email, password (8+ characters), matric number, phone number, course, and pick your assigned **Lecturer**. Tap **Next**.
3. **Step 2 — Workplace & Dates:**
   - Fill in your company name, address, phone number, and workplace email.
   - Choose your **Internship start date**, **Total weeks** (default 14), and tap your **Working days** (Mon–Fri selected by default).
   - Optionally add your **Industry supervisor** details (you can leave this blank if not assigned yet).
4. Tap **Create account**. You will be signed in straight away.

## 2. Daily Clock In, Clock Out & Day Off
- **Clock In:** On the **Dashboard** (or **Attendance** tab), choose **On-site** or **WFH**, then tap **Clock In**. For On-site, allow location permission so your workplace location is recorded.
- **Clock Out:** When your shift ends, tap **Clock out**. Your shift card turns green (**Shift completed**) and syncs across Dashboard and Attendance.
- **Day Off / MC:** Tap **Day Off / MC** to report medical leave, public holiday, or approved leave. Attach a photo or PDF of your MC slip when choosing **MC**.

## 3. Writing & Exporting Your Daily Logbook
1. Open the **Logbook** tab. Use the day pills (Mon, Tue, Wed...) or tap a day card to focus it, then tap again to open full details.
2. Tap **Write entry** (or **Edit entry** to update a saved day).
3. You can write your entry in 3 easy ways:
   - **Write yourself** in plain paragraphs or numbered tasks (`1.`, `2.`, `3.`).
   - **AI Help:** Add short notes and/or attach photos or PDFs, tick the **AI permission box**, and tap **AI Help**. It reads your notes and attachments and writes a natural student-style entry (plain paragraphs if you didn't use numbers, or numbered list if you typed `1.`, `2.`).
   - **Guided Entry / Merge Calendar:** Use **Guided entry** to answer 4 simple questions, or tap **Merge Calendar** to pull in notes and photos you saved earlier on your Calendar.
4. Tap **Add More / Choose Files** to attach up to 5 photos, camera captures, or PDFs.
5. Tap **Submit** or **Update Entry**. A light-green confirmation card pops up with a chime once saved.
6. **Change Working Days:** Tap **Edit** on your weekly schedule bar, toggle your working days, and tap **Save**.
7. **Export PDF:** Tap **Export PDF**, select your university (or add yours with a logo), preview, and download/share your full logbook PDF.

## 4. Planning with the Calendar
- Switch between **Month**, **Week**, and **Strip** views at the top.
- Tap **+ Add** in Strip view to create a **Note** or **Task**:
  - Start time automatically uses your current time (1 hour duration), which you can adjust anytime.
  - Attach a photo via **Choose from photos** or **Take photo** (shows a **Pending** preview before saving).
- Notes saved on Strip view automatically appear as bullet points inside the Month and Week views.

## 5. Messaging Your Lecturer & Supervisor
- Open the **Messages** tab.
- **Switch contact:** Tap the contact's name at the top bar to toggle directly between your **Faculty Lecturer** and **Company Supervisor**.
- **Send media:** Tap the attach icon to send multiple photos, take a photo with the camera, or attach documents/PDFs with a caption. Tap any sent photo to view it full-screen.
- **Reply & keyboard:** Swipe right on a message to reply; tap anywhere on the chat background to hide the keyboard.

## 6. Daily Brief, Notifications & Profile
- **Daily Brief (Floating Checklist Button):** Available on every screen. Drag it anywhere along the left or right edge; tap it to check off tasks or jump to missing logbook days.
- **Notifications (Bell Icon):** Tap the bell on the Dashboard to see alerts grouped by **Today**, **Yesterday**, and earlier dates. Swipe left to clear an item or tap **Mark all** to mark everything read.
- **Profile & Memories:** Tap your profile photo in the header to view your registration details, company info, and **Memories** (all photos you uploaded in one gallery). Tap your profile photo or cover banner to update them anytime.

## 7. Quick Troubleshooting Tips
- **No internet?** A dark popup with a red **X** will tell you cleanly — reconnect and tap **Retry** without losing your form.
- **Need to edit a past entry?** Open **Logbook**, pick the week, tap the day card twice, and tap **Edit entry** (entries stay editable while pending review).
