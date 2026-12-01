# SETUP - everything you have to do

Follow the parts **in order** and tick each box. Parts 1 to 7 give you a working app. Parts 8 to 11 are optional extras. Part 12 explains daily use. Part 13 is for release builds, and the checklist at the end is for going live.

> Health check any time (Windows PowerShell, in the project folder):
> `powershell -ExecutionPolicy Bypass -File scripts\check-setup.ps1`
> It checks Flutter, Java, your settings file and Git, and it never prints your keys.

## What the app does

- **Admin** and **employee** roles, enforced by the database.
- **Leads** (customers) with filters, history, CSV import, social-media leads, delete and restore.
- **Follow-ups**: due today, hot leads, pickups, work pending, work done, delivery.
- **Tasks**, **chat**, **daily cash book**, **reports**.
- **Attendance is marked by the admin only.** Employees see their own record, read only.
- **Location is shared only while an employee is on duty** (marked present by the admin and not yet checked out). The admin sees it on a live map.

## Accounts you need

| What | Cost | Needed for |
|---|---|---|
| Supabase | free plan | database, login, server functions (Part 2) |
| GitHub | free plan | nightly backup (Part 11) |
| Firebase | free plan | push notifications (Part 8, optional) |
| Meta developer account | free | Facebook / Instagram / WhatsApp leads (Part 10, optional) |
| Apple Developer Program | about USD 99 per year | iPhone distribution only (Part 13) |

---

## Part 1 - Tools on your PC

- [ ] Flutter SDK (stable): `flutter --version` works in PowerShell.
- [ ] Android Studio with the Android SDK, Platform-Tools and a recent SDK Platform.
- [ ] `flutter doctor --android-licenses` (answer `y`), then `flutter doctor` shows no red X under Android toolchain.
- [ ] Git (`git --version`).
- [ ] **JDK 17** for Gradle. Check it exists: `Test-Path "D:\Program Files\Java\jdk-17\bin\java.exe"`.
    - `True`: `android\gradle.properties` already points there.
    - `False`: either set `org.gradle.java.home=C:/Program Files/Android/Android Studio/jbr` (use forward slashes), or install "Temurin 17" and point to its folder.
    - Java 24/25 breaks the Gradle build with the message `25.0.3`. If you see it, fix this line, then run `cd android; .\gradlew --stop; cd ..; flutter clean`.

The first Android build takes 5 to 15 minutes. Gradle warnings such as "support for Gradle 8.14, AGP 8.11.1 or Kotlin 2.2.20 will soon be dropped" are harmless for now.

---

## Part 2 - Supabase: project and database

### 2.1 Create the project
- [ ] supabase.com, then **New project**. Choose a name, a strong database password (**save it**), and the nearest region (India: Mumbai). Wait 1 to 2 minutes.

### 2.2 Run the four migrations
In the left sidebar open **SQL Editor** and click **New query**. For each file below: open it in Notepad, copy everything, paste it, and click **Run**. Expect "Success". **Run them in this order, each only once** (a second run says "already exists").

| Order | File | What it adds |
|---|---|---|
| 1 | `supabase/migrations/0001_schema.sql` | tables, security rules, triggers |
| 2 | `supabase/migrations/0002_push_and_import.sql` | push tokens, quiet CSV imports |
| 3 | `supabase/migrations/0003_admin_attendance_tracking.sql` | admin-only attendance, team map status, Locate now, history, work settings, forgot-password requests |
| 4 | `supabase/migrations/0004_soft_delete.sql` | delete and restore for tasks and follow-ups |

- [ ] All four ran without a red error. A red error: copy the message and ask for help.

Check that 0003 and 0004 worked (run in a new query):
```sql
select (select count(*) from public.app_settings) as settings_rows,
       exists (select 1 from information_schema.columns
               where table_schema='public' and table_name='tasks' and column_name='is_deleted') as soft_delete_ready;
```
You should see `1` and `true`.

> If the app logs `Skipping app_settings` or `Skipping activity: Could not find the table`, or the Team Location screen says `Could not find the function public.team_status`, migration 0003 has not been run. Run it, then reopen the app.

### 2.3 Sign-up switch
- [ ] **Authentication → Sign In / Providers**, then turn **OFF** "Allow new users to sign up". Only the admin creates accounts.

---

## Part 3 - First admin login

- [ ] **Authentication → Users → Add user → Create new user**: the owner's email and password, with **Auto Confirm User** ticked.
- [ ] Make that user the admin (SQL Editor, new query, use the same email):
```sql
insert into public.profiles (id, full_name, email, role)
select id, 'Owner Name', email, 'admin' from auth.users
where email = 'owner@example.com';
```

---

## Part 4 - Keys and app settings

The app uses the **publishable** key. The old "anon" key is deprecated.

- [ ] Supabase → **Project Settings** (gear) → **API Keys** → tab **Publishable and secret API keys**. If there is no publishable key, click **Create new API Keys**.
- [ ] Copy the **Project URL** (`https://xxxx.supabase.co`) and the **Publishable key** (`sb_publishable_...`).
- [ ] Create the settings file:
```powershell
cd D:\Flutter_Projects\lediha_crm
Copy-Item env.json.example assets\config\env.json
notepad assets\config\env.json
```
```json
{
  "SUPABASE_URL": "https://xxxx.supabase.co",
  "SUPABASE_PUBLISHABLE_KEY": "sb_publishable_xxxxxxxx"
}
```
- [ ] `git status` must **not** list `env.json` (it is git-ignored).
- [ ] After changing this file, **stop the app and Run again** (hot reload does not reload it).

Never put the **secret** key (`sb_secret_...`) in the app. It is only for the backup job (Part 11).

---

## Part 5 - Run the app

```powershell
flutter pub get
flutter analyze
flutter run --release
```

Use `--release` when judging speed. Debug mode is several times slower on purpose, and emulators are slower again.

### Emulator
- [ ] Android Studio → Device Manager → Create device → system image **API 34 or 35 with Google Play** → start it.
- [ ] To test location: emulator side bar `...` → Location → set a point → Send.

### Your phone
- [ ] Settings → About phone → tap **Build number** 7 times.
- [ ] Developer options → **USB debugging** ON. On Oppo/Realme also **Install via USB** ON.
- [ ] USB mode **File transfer**, accept "Allow USB debugging?", then `flutter devices` lists the phone.

### First start: what you should see
1. The login screen. If you see **"setup needed"**, Part 4 is not finished.
2. After login: **"Permissions this app uses"**, then the app's explanation for **Location**, then your phone's own dialog ("While using the app / Only this time / Don't allow"). Choose **While using the app**. If the phone's location switch is off, you are offered to open the settings.
3. Then the explanation for **Notifications**.

If you tapped "Don't allow" earlier, the phone will not ask again. Use **More → App permissions → Allow**. It opens the phone settings if needed.

- [ ] Admin: the dashboard shows pipeline, workload and recent leads.
- [ ] Add a lead (Leads → Add TV Lead). Add one with the same phone number to see the duplicate warning.
- [ ] Offline test: airplane mode, add a lead (the cloud icon shows a number), airplane mode off, and the number returns to 0.

---

## Part 6 - Employee accounts (server function)

Creating logins needs a secret key, so a small server function does it.

- [ ] **Edge Functions → Deploy a new function → Via Editor**. Name: `manage-employee`. Paste all of `supabase/functions/manage-employee/index.ts` and **Deploy**.
- [ ] Open the function → **Details** → switch **Verify JWT OFF** (required with the new keys; the function checks that the caller is an admin).
- [ ] In the app: **More → Employees → Add employee** (name, email, starting password).
- [ ] Sign in as that employee on a second phone or emulator.

Without the function you can add an employee by hand: Authentication → Users → Add user, then
```sql
insert into public.profiles (id, full_name, email, phone, role)
select id, 'Employee Name', email, '9876543210', 'employee' from auth.users where email = 'emp@example.com';
```

**Forgot password:** an employee taps "Forgot password?" on the login screen. The admin gets an alert, then **More → Employees → open the person → Reset password**. People can change their own password in **More → My Profile & Password**.

---

## Part 7 - Attendance and live location (test with two phones)

How it works:
- Only the **admin** marks attendance (More → Attendance). The database blocks employees from writing it.
- When an employee is **on duty** (marked present, not yet checked out), their phone starts sharing location by itself. When the admin checks them out, sharing stops.
- The admin sees everyone on the map (top bar map icon), with a status for each person.

Test:
- [ ] Admin: **More → Attendance → Present now** for the employee.
- [ ] Employee phone: open the app and allow location when asked. The GPS icon in the top bar turns green and a notification says location is shared.
- [ ] Admin: open the map icon. The employee appears within a minute or two.
- [ ] Admin: tap **Locate now** under the employee. A fresh position arrives within seconds if their app is running.
- [ ] Admin: tap **Route** for the day's path and distance.
- [ ] Admin: **Check out now**. Sharing stops on the employee phone.
- [ ] **Test with your own phone:** on the Team Location screen tap the GPS button. A blue marker shows your position. This proves the whole chain works.

Nobody on the map? The map explains why under each person:

| Message | Fix |
|---|---|
| Off duty | Mark them present in Attendance. |
| On duty, no position yet / never opened the app | They must sign in on their phone and allow location. |
| App last used ... ago | Ask them to open the app. |
| Signal lost | Their GPS or location permission is off. Tap Locate now or call them. |
| Banner "Basic mode" | Migration 0003 has not been run (Part 2.2). |

On the employee phone: allow location and notifications, switch GPS on, and set battery to "Unrestricted" for the app. On an emulator, set a position (Part 5).

Settings you can change: **More → Work Settings** (shift start, late allowance, how often location is saved).

---

## Part 8 - Push notifications (optional, Android)

Alerts for new leads, tasks and chat messages, even when the app is closed.

1. [ ] console.firebase.google.com → Add project → Add app → **Android**, package name `com.lediha.lediha_crm` (must equal `applicationId` in `android/app/build.gradle.kts`).
2. [ ] Download `google-services.json` into `android/app/` (it is git-ignored).
3. [ ] Firebase → Project settings → **Service accounts** → **Generate new private key**. Keep that JSON private and never commit it.
4. [ ] Firebase → Project settings → Cloud Messaging: "Firebase Cloud Messaging API (V1)" must say **Enabled**.
5. [ ] Supabase → Edge Functions → **Secrets**: `PUSH_WEBHOOK_SECRET` (a long random text you invent) and `FCM_SERVICE_ACCOUNT` (the whole content of the JSON file).
6. [ ] Edge Functions → Deploy a new function → Via Editor → `send-push` → paste `supabase/functions/send-push/index.ts` → Deploy → **Verify JWT OFF**.
7. [ ] SQL Editor, once, with your values (the secret equals `PUSH_WEBHOOK_SECRET`):
```sql
insert into private.push_settings (id, function_url, secret)
values (1, 'https://YOUR_REF.supabase.co/functions/v1/send-push', 'THE_SAME_RANDOM_TEXT')
on conflict (id) do update set function_url = excluded.function_url, secret = excluded.secret;
```
8. [ ] Stop the app and Run again on a real phone, sign in as an employee, allow notifications, and close the app.
9. [ ] Test:
```sql
insert into public.notifications (user_id, title, body)
select id, 'Test alert', 'Push works' from public.profiles where email = 'emp@example.com';
```
Nothing arrives? Run `select * from net._http_response order by created desc limit 5;` and read Edge Functions → send-push → Logs. 403 means the two secrets differ. 500 means `FCM_SERVICE_ACCOUNT` is wrong.

iPhone push needs an Apple Developer account, `GoogleService-Info.plist` and a Mac. Do it later.

---

## Part 9 - Import customers from a CSV file (admin)

- [ ] **More → Import leads (CSV) → Get sample file** shows the format. Required columns: `name`, `phone`.
- [ ] In Excel, save as **CSV UTF-8** and format the phone column as **Text** (otherwise Excel writes 9.87E+09).
- [ ] Choose the file, check the preview (new, duplicate, problems), choose who to assign them to, and tap **Import**.

---

## Part 10 - Facebook / Instagram / WhatsApp leads (optional)

1. [ ] Deploy `supabase/functions/meta-webhook/index.ts` (name `meta-webhook`), **Verify JWT OFF**. Re-deploy it whenever the file changes (the Retry button needs the latest version).
2. [ ] Edge Functions → **Secrets**: `META_VERIFY_TOKEN` (any long random text), `META_APP_SECRET`, `META_PAGE_ACCESS_TOKEN`.
3. [ ] developers.facebook.com → create an app (type Business) → add **Webhooks**. Callback URL `https://YOUR_REF.supabase.co/functions/v1/meta-webhook`, verify token = your `META_VERIFY_TOKEN`. Subscribe the Page to `leadgen`, and WhatsApp / Instagram / Messenger to `messages`.
4. [ ] Name lead-form questions `tv_brand`, `tv_model`, `tv_issue` so they fill those fields.
5. [ ] Meta's app review and business verification can take days to weeks. Use Meta's test mode meanwhile.
6. [ ] In the app: **More → Social Media Leads** shows whether the three secrets are set (never their values), the callback URL, the last lead received, failures and a **Retry** button.

---

## Part 11 - Nightly backup (GitHub)

The free Supabase plan has no managed backups, so this job is your safety net.

1. [ ] Create a **private** GitHub repository and push the project (`git status` must not show `env.json`).
2. [ ] Supabase → Project Settings → API Keys → create a **Secret key** named `backup` and copy it.
3. [ ] GitHub repo → Settings → Secrets and variables → Actions → **New repository secret**: `SUPABASE_URL` (your project URL) and `SUPABASE_SECRET_KEY` (the `sb_secret_...` key, no quotes or spaces).
4. [ ] Actions tab → **nightly-backup** → **Run workflow**. When it is green, open the run and download the artifact (one CSV per table). It then runs every night at 02:00 India time and keeps 30 days.
5. [ ] The admin can also export from the app: **More → Export All Data (CSV)**, and the Leads and Reports screens export what is filtered on screen.

Optional housekeeping: the location table grows over time. Delete points older than 90 days with
```sql
select public.prune_old_location_pings(90);
```

---

## Part 12 - Daily use (admin)

| Task | Where |
|---|---|
| Add or import leads | Leads, or More → Import leads |
| Filter leads | Leads → filter button (source, owner, dates, follow-up due), then Export |
| Assign a lead | open the lead → Assigned to |
| See who changed what | open a lead or task → History |
| Mark attendance | More → Attendance (Present now, Check out now, Absent, Leave, Edit with a reason) |
| See who is where | top bar map icon |
| Delete a lead / customer | open the lead and tap the bin, or long-press it in the list |
| Delete a task / follow-up | task sheet → Delete; follow-up menu → Delete |
| Restore anything | More → Deleted Items |
| Reports with filters | More → Reports (date range and employee, matching CSV export) |
| Shift and location settings | More → Work Settings |
| Add or deactivate people | More → Employees (open a person for details) |

Delete hides a record for everyone but keeps it in the database, so you can restore it and the history stays complete. Employees cannot delete or restore anything. Deactivate people instead of deleting them, so their history stays intact.

---

## Part 13 - Release builds

### Android APK for employees
1. [ ] Create a signing key **outside** the project (type `yes` when asked "Is CN=... correct?"):
```powershell
mkdir D:\Flutter_Projects\keys
keytool -genkey -v -keystore D:\Flutter_Projects\keys\lediha-release.jks -keyalg RSA -keysize 2048 -validity 10000 -alias lediha
```
**Back up that file and its passwords.** If you lose them you can never update the installed app.
2. [ ] Create `android\key.properties` (git-ignored):
```
storePassword=YOUR_PASSWORD
keyPassword=YOUR_PASSWORD
keyAlias=lediha
storeFile=D:/Flutter_Projects/keys/lediha-release.jks
```
3. [ ] `flutter build apk --release` gives `build\app\outputs\flutter-apk\app-release.apk`. Your `assets\config\env.json` is bundled automatically. Share the APK by WhatsApp or Drive. Employees must allow "Install unknown apps".

### iPhone
- [ ] A **Mac with Xcode** is required (iPhone apps cannot be built on Windows).
- [ ] TestFlight or App Store needs the **Apple Developer Program, about USD 99 per year**. A free Apple ID only runs the app on your own iPhone for 7 days.
- [ ] On the Mac: copy `assets/config/env.json`, run `flutter pub get`, then open `ios/Podfile` and add this inside `post_install ... target.build_configurations.each do |config|` (without it, permission screens always say "denied"):
```ruby
config.build_settings['GCC_PREPROCESSOR_DEFINITIONS'] ||= [
  '$(inherited)',
  'PERMISSION_LOCATION=1',
  'PERMISSION_NOTIFICATIONS=1',
]
```
- [ ] Open `ios/Runner.xcworkspace` in Xcode → Runner → Signing & Capabilities → choose your Team. Then `flutter build ipa`, upload with Xcode or Transporter, and invite employees in TestFlight.
- [ ] `ios/Runner/Info.plist` already has the location texts and the background-location key.

---

## Before going live - checklist

- [ ] Sign-up is OFF (Part 2.3).
- [ ] All four migrations ran, and the check query in Part 2.2 shows `1` and `true`.
- [ ] `manage-employee` is deployed (Verify JWT OFF), and every employee has their own login.
- [ ] The Work Settings screen shows the right shift start and late allowance.
- [ ] You tested attendance and location with two phones (Part 7).
- [ ] Employees were told that location is recorded **only while on duty**, and gave written consent (India's DPDP Act applies to personal data).
- [ ] Employees allowed location and notifications, and set battery to "Unrestricted" for the app.
- [ ] The nightly backup ran once and you opened a CSV from it.
- [ ] The signing key and its passwords are saved in two places.
- [ ] `git status` shows no `env.json`, `key.properties`, `google-services.json`, Firebase service-account file or `.jks`.

---

## Troubleshooting

| Symptom | Cause and fix |
|---|---|
| `What went wrong: 25.0.3` | Gradle runs on Java 25. Fix `org.gradle.java.home` (Part 1). |
| App shows "setup needed" | `assets\config\env.json` missing or wrong. Part 4, then stop and Run again. |
| Login: "Invalid API key" | Use the publishable key (`sb_publishable_...`) and the exact Project URL. |
| "Invalid login credentials" | The user must be Auto Confirmed and have a row in `profiles` (Part 3). |
| Logs: `Skipping app_settings` / `Skipping activity` | Migration 0003 not run (Part 2.2). |
| Map banner: `Could not find the function public.team_status` (PGRST202) | Migration 0003 not run. The map still works in "Basic mode" until you run it. |
| Location pop-up never appears | The phone only asks once. More → App permissions → Allow (or phone Settings → Apps → LEDiHA → Permissions → Location). |
| Nobody on the map | See the table in Part 7 (mark present, employee opens the app, allows location, GPS on). |
| Delete / Deleted Items do nothing for tasks | Migration 0004 not run. |
| Attendance changes rejected | Only the admin can write attendance (migration 0003). Employees see "could not sync" for any attempt. |
| App is slow | Use `flutter run --release` or the release APK, and test on a real phone. |
| Employee changes do not arrive | More → "Some changes could not sync" shows the reason (usually a lead was reassigned). |
| Push does nothing | Part 8, last step: check `net._http_response` and the function logs. |
| `No matching client found for package name` | The package name in `google-services.json` must equal `applicationId`. |
| Build error about `minSdkVersion` | `android\app\build.gradle.kts` must contain `maxOf(flutter.minSdkVersion, 23)`. |
| Build error about `compileSdk 36` | Set `compileSdk = 36` in `android\app\build.gradle.kts` and install SDK Platform 36 in Android Studio's SDK Manager. |
| `SDK location not found` | Run `flutter doctor`. `android\local.properties` is created automatically. |
| `flutter devices` does not list the phone | Another cable, USB mode File transfer, accept the prompt, enable "Install via USB". |
| `INSTALL_FAILED_USER_RESTRICTED` | Allow the install on the phone or enable "Install via USB". |
| Backup job 401/403 | The GitHub secret must be a Supabase **secret** key, with no quotes or spaces. |
| `git status` shows `env.json` | `git rm --cached assets/config/env.json`, commit. The `.gitignore` must be UTF-8 in the project root. |
| Supabase project paused | Free projects pause after about a week of no use. Open the dashboard and click Restore. Daily use prevents it. |

<br>
<br>