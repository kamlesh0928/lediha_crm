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

- [x] Flutter SDK (stable): `flutter --version` works in PowerShell.
- [x] Android Studio with the Android SDK, Platform-Tools and a recent SDK Platform.
- [x] `flutter doctor --android-licenses` (answer `y`), then `flutter doctor` shows no red X under Android toolchain.
- [x] Git (`git --version`).
- [x] **JDK 17** for Gradle. Check it exists: `Test-Path "D:\Program Files\Java\jdk-17\bin\java.exe"`.
    - `True`: `android\gradle.properties` already points there.
    - `False`: either set `org.gradle.java.home=C:/Program Files/Android/Android Studio/jbr` (use forward slashes), or install "Temurin 17" and point to its folder.
    - Java 24/25 breaks the Gradle build with the message `25.0.3`. If you see it, fix this line, then run `cd android; .\gradlew --stop; cd ..; flutter clean`.

The first Android build takes 5 to 15 minutes. Gradle warnings such as "support for Gradle 8.14, AGP 8.11.1 or Kotlin 2.2.20 will soon be dropped" are harmless for now.

---

## Part 2 - Supabase: project and database

### 2.1 Create the project
- [x] supabase.com, then **New project**. Choose a name, a strong database password (**save it**), and the nearest region (India: Mumbai). Wait 1 to 2 minutes.

### 2.2 Run the five migrations
In the left sidebar open **SQL Editor** and click **New query**. For each file below: open it in Notepad, copy everything, paste it, and click **Run**. Expect "Success". **Run them in this order, each only once** (a second run says "already exists").

| Order | File | What it adds |
|---|---|---|
| 1 | `supabase/migrations/0001_schema.sql` | tables, security rules, triggers |
| 2 | `supabase/migrations/0002_push_and_import.sql` | push tokens, quiet CSV imports |
| 3 | `supabase/migrations/0003_admin_attendance_tracking.sql` | admin-only attendance, team map status, Locate now, history, work settings, forgot-password requests |
| 4 | `supabase/migrations/0004_soft_delete.sql` | delete and restore for tasks and follow-ups |
| 5 | `supabase/migrations/0005_service_status_text.sql` | the typed "Service Status" on every lead |

- [x] All five ran without a red error. A red error: copy the message and ask for help.

Check that 0003 and 0004 worked (run in a new query):
```sql
select (select count(*) from public.app_settings) as settings_rows,
       exists (select 1 from information_schema.columns
               where table_schema='public' and table_name='tasks' and column_name='is_deleted') as soft_delete_ready;
```
You should see `1` and `true`.

> If the app logs `Skipping app_settings` or `Skipping activity: Could not find the table`, or the Team Location screen says `Could not find the function public.team_status`, migration 0003 has not been run. Run it, then reopen the app.

### 2.3 Sign-up switch
- [x] **Authentication → Sign In / Providers**, then turn **OFF** "Allow new users to sign up". Only the admin creates accounts.

---

## Part 3 - First admin login

- [x] **Authentication → Users → Add user → Create new user**: the owner's email and password, with **Auto Confirm User** ticked.
- [x] Make that user the admin (SQL Editor, new query, use the same email):
```sql
insert into public.profiles (id, full_name, email, role)
select id, 'Owner Name', email, 'admin' from auth.users
where email = 'owner@example.com';
```

---

## Part 4 - Keys and app settings

The app uses the **publishable** key. The old "anon" key is deprecated.

- [x] Supabase → **Project Settings** (gear) → **API Keys** → tab **Publishable and secret API keys**. If there is no publishable key, click **Create new API Keys**.
- [x] Copy the **Project URL** (`https://xxxx.supabase.co`) and the **Publishable key** (`sb_publishable_...`).
- [x] Create the settings file:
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
- [x] `git status` must **not** list `env.json` (it is git-ignored).
- [x] After changing this file, **stop the app and Run again** (hot reload does not reload it).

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
- [x] Android Studio → Device Manager → Create device → system image **API 34 or 35 with Google Play** → start it.
- [x] To test location: emulator side bar `...` → Location → set a point → Send.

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

- [x] **Edge Functions → Deploy a new function → Via Editor**. Name: `manage-employee`. Paste all of `supabase/functions/manage-employee/index.ts` and **Deploy**.
- [x] Open the function → **Details** → switch **Verify JWT OFF** (required with the new keys; the function checks that the caller is an admin).
- [x] In the app: **More → Employees → Add employee** (name, email, starting password).
- [x] Sign in as that employee on a second phone or emulator.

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

1. [x] console.firebase.google.com → Add project → Add app → **Android**, package name `com.lediha.lediha_crm` (must equal `applicationId` in `android/app/build.gradle.kts`).
2. [x] Download `google-services.json` into `android/app/` (it is git-ignored).
3. [x] Firebase → Project settings → **Service accounts** → **Generate new private key**. Keep that JSON private and never commit it.
4. [x] Firebase → Project settings → Cloud Messaging: "Firebase Cloud Messaging API (V1)" must say **Enabled**.
5. [x] Supabase → Edge Functions → **Secrets**: `PUSH_WEBHOOK_SECRET` (a long random text you invent) and `FCM_SERVICE_ACCOUNT` (the whole content of the JSON file).
6. [x] Edge Functions → Deploy a new function → Via Editor → `send-push` → paste `supabase/functions/send-push/index.ts` → Deploy → **Verify JWT OFF**.
7. [x] SQL Editor, once, with your values (the secret equals `PUSH_WEBHOOK_SECRET`):
```sql
insert into private.push_settings (id, function_url, secret)
values (1, 'https://YOUR_REF.supabase.co/functions/v1/send-push', 'THE_SAME_RANDOM_TEXT')
on conflict (id) do update set function_url = excluded.function_url, secret = excluded.secret;
```
8. [x] Stop the app and Run again on a real phone, sign in as an employee, allow notifications, and close the app.
9. [x] Test:
```sql
insert into public.notifications (user_id, title, body)
select id, 'Test alert', 'Push works' from public.profiles where email = 'emp@example.com';
```
Nothing arrives? Run `select * from net._http_response order by created desc limit 5;` and read Edge Functions → send-push → Logs. 403 means the two secrets differ. 500 means `FCM_SERVICE_ACCOUNT` is wrong.

iPhone push needs an Apple Developer account, `GoogleService-Info.plist` and a Mac. Do it later.

---

## Part 9 - Import customers from a CSV file (admin)

- [x] **More → Import leads (CSV) → Get sample file** shows the format. Required columns: `name`, `phone`.
- [x] In Excel, save as **CSV UTF-8** and format the phone column as **Text** (otherwise Excel writes 9.87E+09).
- [x] Choose the file, check the preview (new, duplicate, problems), choose who to assign them to, and tap **Import**.

---

## Part 10 - Facebook / Instagram / WhatsApp leads (optional)

### How leads reach the app

| Where the customer comes from | What Meta sends | Lead source in the app |
|---|---|---|
| Facebook **Lead Ad** (instant form) | `leadgen` event, the function fetches the form answers | `facebook` |
| Instagram **Lead Ad** (same form, shown on Instagram) | same `leadgen` event, platform = Instagram | `instagram` |
| **Click-to-WhatsApp ad**, or any message to your WhatsApp number | `messages` event | `whatsapp` (ad name and ad id are saved in the lead when the chat came from an ad) |
| Instagram DM / Messenger message (including Click-to-Messenger ads) | `messages` event | `instagram` / `messenger` |

Rules the function follows:
- Each event creates a lead only once (Meta resending an event never creates a second lead).
- One lead per WhatsApp number / Messenger user. A repeat message from the same person does **not** create another lead. Add a new lead by hand if the same customer brings a second TV.
- The new lead is **unassigned**. Only the admin sees it until it is assigned (employees see only their own leads). The admin gets a "new lead" alert.
- Every event, good or failed, is listed in **More -> Social Media Leads**, with a **Retry** button.

### 10.1 Prerequisites (do these first; they cause most delays)
- [ ] A **Facebook Page** and an **Instagram professional account linked to that Page**.
- [ ] A **Meta Business portfolio** (business.facebook.com) that owns the Page, the Instagram account, the ad account and the WhatsApp account. The client must be an **Admin** of it. Give yourself access (Business settings -> People) so you can finish the setup.
- [ ] For WhatsApp, the number must be on the **WhatsApp Business Platform (Cloud API)**. The ordinary WhatsApp Business **app** alone does not send messages to a webhook. Two ways:
  - Register a new number on the Cloud API (the number cannot be in use on the normal WhatsApp app), **or**
  - Use Meta's **Coexistence** option so the client keeps using the Business app on the phone while the Cloud API receives the messages too.
- [ ] A Click-to-WhatsApp ad must point to **that same number**.

### 10.2 Deploy the function
1. [x] Edge Functions -> Deploy a new function -> Via Editor -> name `meta-webhook` -> paste `supabase/functions/meta-webhook/index.ts` -> Deploy -> **Verify JWT OFF**.
2. [ ] **Re-deploy it now.** This version calls Graph API v26.0 (the old v21.0 stops working in January 2027) and saves the ad name for WhatsApp leads.
3. [ ] Your webhook address is `https://YOUR_REF.supabase.co/functions/v1/meta-webhook` (also shown in the app).

### 10.3 Create the Meta app
1. [ ] developers.facebook.com -> **Create app** -> use case **Other / Business** type -> connect it to the client's Business portfolio.
2. [ ] App settings -> Basic: copy the **App secret** (this is `META_APP_SECRET`).
3. [ ] Add products: **Webhooks**, **WhatsApp**, **Messenger** and **Instagram** (only the ones you use).

### 10.4 Get the Page access token (`META_PAGE_ACCESS_TOKEN`)
It needs these permissions: `leads_retrieval`, `pages_show_list`, `pages_manage_metadata`, `pages_read_engagement`, `pages_messaging`, `instagram_manage_messages`, `pages_manage_ads`.
- Simplest and safest for a single business: Business settings -> Users -> **System users** -> Add (Admin) -> assign the **Page** (full control) and the **app** -> **Generate token** with the permissions above. A system-user token does not expire.
- [ ] Put it in Supabase -> Edge Functions -> **Secrets** as `META_PAGE_ACCESS_TOKEN`.

### 10.5 Secrets in Supabase
- [ ] `META_VERIFY_TOKEN` = any long random text you invent.
- [ ] `META_APP_SECRET` = from 10.3.
- [ ] `META_PAGE_ACCESS_TOKEN` = from 10.4.
- After saving secrets, re-deploy or restart the function so it reads them.

### 10.6 Connect the webhooks (Meta App Dashboard -> Webhooks)
Use the same callback URL and `META_VERIFY_TOKEN` each time. Meta checks the address when you click **Verify and save**; if it fails, the secret or the deployment is wrong.

| Object | Fields to subscribe |
|---|---|
| **Page** | `leadgen`, and `messages` (for Messenger) |
| **Instagram** | `messages` |
| **WhatsApp Business Account** (WhatsApp -> Configuration) | `messages` |

Then:
- [ ] **Subscribe the Page to the app** (webhook subscription alone is not enough for lead forms). In Graph API Explorer, with the Page token, send `POST /{PAGE_ID}/subscribed_apps` with `subscribed_fields=leadgen,messages`. Check it with `GET /{PAGE_ID}/subscribed_apps`.
- [ ] **Lead Ads only:** the Page must give the app access to leads. Business settings -> Integrations -> **Leads access** (or Page settings -> Leads Access) -> assign **CRM access** to the app. Without this, the lead event arrives but fetching the form fails (shows as **failed** in Social Media Leads).
- [ ] **WhatsApp:** in WhatsApp -> Configuration, the webhook must be set for the **WhatsApp Business Account** that owns the number, and the number must be connected.
- [ ] **Instagram DMs:** Instagram account -> Settings -> Messages and story replies -> **Allow access to messages** for connected tools.

### 10.7 Lead form questions
- [ ] In the Lead Ad form use the standard fields **Full name** and **Phone number**. Add custom questions with these exact **keys**: `tv_brand`, `tv_model`, `tv_issue` (they fill the TV fields). Any other answers are saved in the lead notes.

### 10.8 Test every channel (use test mode first)
1. [ ] **Webhook check:** Meta Dashboard -> Webhooks -> **Verify and save** succeeds.
2. [ ] **Lead Ads:** developers.facebook.com/tools/lead-ads-testing -> choose the Page and form -> **Create lead**. Within seconds a lead appears in the app (source Facebook). Test an Instagram placement form the same way.
3. [ ] **WhatsApp:** from another phone send a message to the business number. A lead appears (source WhatsApp, phone filled in). Then tap the real ad (see 10.9) to confirm the ad name is saved.
4. [ ] **Instagram / Messenger:** send a DM from another account. A lead appears (name "Instagram user" / "Messenger user"; the sender id is in the notes).
5. [ ] In the app: **More -> Social Media Leads**. All three secrets show a green tick, the last lead received is shown, and failures are zero. A red failure: tap **Retry** after fixing the cause. Error text such as `Graph API 190` means the token is wrong or expired; `Graph API 100` / `403` usually means missing permission or Leads access (10.6).
6. [ ] Check logs when nothing arrives: Supabase -> Edge Functions -> meta-webhook -> **Logs**. `401 Bad signature` means `META_APP_SECRET` is wrong.

### 10.9 Going live
- [ ] While the Meta app is in **Development mode** it only delivers real data for people with a role on the app (admins, developers, testers). For real customers: complete **Business verification**, then **App Review** for the permissions in 10.4 (`leads_retrieval`, `pages_messaging`, `instagram_manage_messages`, WhatsApp permissions) and switch the app to **Live**. This takes days to weeks. A system user on the client's own business portfolio can speed this up, since it is the client's own Page.
- [ ] Place a small real ad for each source (Lead Ad on Facebook and Instagram, and a Click-to-WhatsApp ad) and confirm the leads appear before spending the full budget.
- [ ] Lead Ads: also check that the lead reaches the app for a form submitted on **Instagram**.
- [ ] The admin assigns new leads to a technician (they appear unassigned). Open **Social Media Leads** daily for the first week.

### Limits to know
- Meta does not send old leads. Only leads created **after** the webhook is working arrive. Download earlier leads from Meta Leads Center as CSV and use **Part 9** (import).
- If the app or the Supabase function is down, Meta retries for a while, and the admin can use **Retry** for failed events. Events that Meta never delivered are not recoverable except from Leads Center.
- Tokens: a normal user token expires; use the system-user token from 10.4.

---

## Part 11 - Backups

The nightly GitHub backup is switched OFF in this project (the workflow only runs by hand).

- [x] Export data regularly: **More -> Export All Data (CSV)** (the admin phone also saves a daily copy when the app is opened).
- [x] The free Supabase plan keeps no backups of its own, so keep your exports somewhere safe (Google Drive, a PC folder).
- [x] To turn the nightly backup back on: put `schedule: - cron: "30 20 * * *"` back under `on:` in `.github/workflows/nightly-backup.yml`, add the GitHub secrets `SUPABASE_URL` and `SUPABASE_SECRET_KEY` (a Supabase secret key), and run the workflow once from the Actions tab.
- [x] Optional housekeeping: delete location points older than 90 days with `select public.prune_old_location_pings(90);`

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
- [ ] All five migrations ran, and the check query in Part 2.2 shows `1` and `true`.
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