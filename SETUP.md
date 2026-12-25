# SETUP

Follow the parts in order and tick each box. Parts 1-7 give a working app. Parts 8-11 are extras. Part 10 is for Meta (Facebook) leads.

Health check (PowerShell, in the project folder): `powershell -ExecutionPolicy Bypass -File scripts\check-setup.ps1`

---

## Part 1 - Tools on your PC
- [ ] Flutter SDK (stable): `flutter --version`
- [ ] Android Studio with SDK and Platform-Tools
- [ ] `flutter doctor --android-licenses`, then `flutter doctor` shows no red X for Android
- [ ] Git: `git --version`
- [ ] JDK 17, set in `android\gradle.properties` (`org.gradle.java.home`). Java 24/25 breaks the build with `25.0.3`.

## Part 2 - Supabase database
- [ ] supabase.com -> **New project** (India: Mumbai). Save the database password.
- [ ] **SQL Editor**: run each file in `supabase/migrations/` once, in order `0001` to `0005`.
- [ ] Check it (expect `1` and `true`):
```sql
select (select count(*) from public.app_settings) as settings_rows,
       exists (select 1 from information_schema.columns
               where table_schema='public' and table_name='tasks' and column_name='is_deleted') as soft_delete_ready;
```
- [ ] **Authentication -> Sign In / Providers**: turn OFF "Allow new users to sign up".

## Part 3 - First admin
- [ ] **Authentication -> Users -> Create new user**, with **Auto Confirm User** ticked.
- [ ] Make that user the admin:
```sql
insert into public.profiles (id, full_name, email, role)
select id, 'Owner Name', email, 'admin' from auth.users where email = 'owner@example.com';
```

## Part 4 - App keys
- [ ] Supabase -> Project Settings -> API Keys: copy the **Project URL** and **Publishable key**.
- [ ] `Copy-Item env.json.example assets\config\env.json`, then fill in both values.
- [ ] `git status` must not list `env.json`. Never put the secret key in the app.

## Part 5 - Run the app
```powershell
flutter pub get
flutter analyze
flutter run --release
```
- [ ] Emulator: API 34 or 35 with Google Play.
- [ ] Phone: tap **Build number** 7 times, turn on **USB debugging** (Oppo/Realme also **Install via USB**).

## Part 6 - Employee accounts
- [ ] Edge Functions -> Deploy via Editor -> `manage-employee` (paste `supabase/functions/manage-employee/index.ts`), **Verify JWT OFF**.
- [ ] In the app: **More -> Employees -> Add employee**, then sign in as them on a second device.

## Part 7 - Attendance and location
Only the admin marks attendance. Location is shared only while the employee is on duty. See Testing below.

## Part 8 - Push notifications (optional, Android)
- [ ] Firebase: add an Android app with package `com.lediha.lediha_crm`; put `google-services.json` in `android/app/`.
- [ ] Firebase -> Project settings -> Service accounts: generate a private key (never commit it). Cloud Messaging API (V1) must be Enabled.
- [ ] Supabase secrets: `PUSH_WEBHOOK_SECRET` (any long random text) and `FCM_SERVICE_ACCOUNT` (the whole JSON file).
- [ ] Deploy function `send-push`, **Verify JWT OFF**.
- [ ] SQL Editor, once:
```sql
insert into private.push_settings (id, function_url, secret)
values (1, 'https://YOUR_REF.supabase.co/functions/v1/send-push', 'THE_SAME_RANDOM_TEXT')
on conflict (id) do update set function_url = excluded.function_url, secret = excluded.secret;
```

## Part 9 - Import leads from CSV
- [ ] **More -> Import leads (CSV)**. Required columns: `name`, `phone`. Save as **CSV UTF-8** with phone formatted as Text.

---

## Part 10 - Meta leads (Facebook, Instagram, WhatsApp)

A click on an ad does **not** create a lead. The person must submit an **Instant Form** or send a message.

**Do first:** download existing leads from Meta Business Suite -> Leads Center (CSV) and import them (Part 9). Meta keeps them for a limited time (about 90 days) and does not send old leads to the app.

### 10.1 Business accounts
- [ ] Facebook Page, with the Instagram professional account linked to it.
- [ ] Business portfolio that owns the Page, Instagram, ad account and WhatsApp. You have Admin access.

### 10.2 Deploy the function
- [ ] Edge Functions -> `meta-webhook` -> paste the **updated** `supabase/functions/meta-webhook/index.ts` -> Deploy -> **Verify JWT OFF**.

### 10.3 Meta app (developers.facebook.com)
- [ ] App created and connected to the business portfolio.
- [ ] Products added: Webhooks (plus WhatsApp, Messenger, Instagram if used).
- [ ] App settings -> Basic: add privacy policy URL, app icon (512-1024 px) and category.
- [ ] Click **Publish**. An unpublished app does not receive real webhooks.

### 10.4 Token that does not expire (business.facebook.com -> Settings)
- [ ] Users -> **System users** -> add an Admin system user.
- [ ] Assign it the Page (full control), the ad account and the app.
- [ ] **Generate token** (expiry: never) with: `leads_retrieval`, `pages_show_list`, `pages_read_engagement`, `pages_manage_metadata`, `pages_manage_ads`, `ads_management`.
  - For Messenger also `pages_messaging`; for Instagram DMs also `instagram_basic`, `instagram_manage_messages`.
- [ ] Graph API Explorer: paste that token, run `GET /{PAGE_ID}?fields=access_token`. The result is the **Page token**.

### 10.5 Supabase secrets (Edge Functions -> Secrets)
- [ ] `META_PAGE_ACCESS_TOKEN` = the Page token from 10.4
- [ ] `META_APP_SECRET` = App settings -> Basic -> App secret
- [ ] `META_VERIFY_TOKEN` = any long random text you invent

### 10.6 Webhooks (App Dashboard -> Webhooks)
Callback URL: `https://YOUR_REF.supabase.co/functions/v1/meta-webhook`. Verify token: your `META_VERIFY_TOKEN`. Click **Verify and save**.
- [ ] **Page**: subscribe `leadgen` (and `messages` for Messenger)
- [ ] **Instagram** (only for DMs): `messages`

### 10.7 Connect the Page
- [ ] Graph API Explorer with the **Page token**: `POST /{PAGE_ID}/subscribed_apps?subscribed_fields=leadgen` (use `leadgen,messages` for Messenger).
- [ ] Check: `GET /{PAGE_ID}/subscribed_apps` lists your app.
- [ ] Business settings -> Integrations -> **Leads access** -> select the Page -> **CRMs** -> **Assign CRMs** -> your app.

### 10.8 WhatsApp and Instagram DMs (skip if not used)
- [ ] The WhatsApp number is on the **Cloud API** (or Coexistence). The normal Business app alone sends nothing.
- [ ] WhatsApp -> Configuration: same callback URL and verify token, subscribe `messages`.
- [ ] Connect the WhatsApp Business Account: `POST /{WABA_ID}/subscribed_apps` (token needs `whatsapp_business_management`).
- [ ] Click-to-WhatsApp ads point to that same number.
- [ ] Instagram app -> Settings -> Messages: **Allow access to messages** for connected tools.

### 10.9 The ad
- [ ] Objective **Leads**, conversion location **Instant forms**.
- [ ] Form uses **Full name** and **Phone number**. Custom question keys: `tv_brand`, `tv_model`, `tv_issue`.

### 10.10 Real customers
- [ ] If test leads work but real ones fail with a permission error: complete **Business verification** and **App Review** for `leads_retrieval` and `pages_manage_ads` (plus messaging or WhatsApp permissions if used).

---

## Part 11 - Backups
- [ ] Export regularly: **More -> Export All Data (CSV)** and keep copies safe. The free Supabase plan has no backups.
- [ ] Optional nightly backup: add `schedule: - cron: "30 20 * * *"` under `on:` in `.github/workflows/nightly-backup.yml` and add GitHub secrets `SUPABASE_URL`, `SUPABASE_SECRET_KEY`.
- [ ] Optional cleanup: `select public.prune_old_location_pings(90);`

## Part 12 - Daily use
| Task | Where |
|---|---|
| Add, filter, assign leads | Leads |
| Social leads and errors | More -> Social Media Leads (new leads are unassigned) |
| Attendance | More -> Attendance |
| Team map | top bar map icon |
| Restore deleted items | More -> Deleted Items |
| Reports | More -> Reports |
| Employees, password reset | More -> Employees |

## Part 13 - Release builds
**Android**
- [ ] Create a key outside the project, and back it up with its passwords:
```powershell
keytool -genkey -v -keystore D:\Flutter_Projects\keys\lediha-release.jks -keyalg RSA -keysize 2048 -validity 10000 -alias lediha
```
- [ ] Create `android\key.properties` with `storePassword`, `keyPassword`, `keyAlias=lediha`, `storeFile=D:/Flutter_Projects/keys/lediha-release.jks`
- [ ] `flutter build apk --release` -> `build\app\outputs\flutter-apk\app-release.apk`

**iPhone** (needs a Mac with Xcode; TestFlight needs the paid Apple Developer Program)
- [ ] Copy `env.json`, run `flutter pub get`.
- [ ] In `ios/Podfile`, inside `post_install ... target.build_configurations.each do |config|`:
```ruby
config.build_settings['GCC_PREPROCESSOR_DEFINITIONS'] ||= [
  '$(inherited)', 'PERMISSION_LOCATION=1', 'PERMISSION_NOTIFICATIONS=1',
]
```
- [ ] Choose your Team in Xcode, then `flutter build ipa`.

---

# Testing (all free)

## A. App
- [ ] Admin login shows the dashboard. A second lead with the same phone shows a duplicate warning.
- [ ] Offline: airplane mode, add a lead, reconnect. The pending count returns to 0.
- [ ] Location (two phones): mark the employee present, allow location, see them on the map, **Locate now**, then check out (sharing stops).
- [ ] Push: close the employee app, then run
```sql
insert into public.notifications (user_id, title, body)
select id, 'Test alert', 'Push works' from public.profiles where email = 'emp@example.com';
```

## B. Meta leads, in this order
1. [ ] **URL check.** Open in a browser; it must show `12345`:
   `https://YOUR_REF.supabase.co/functions/v1/meta-webhook?hub.mode=subscribe&hub.verify_token=YOUR_TOKEN&hub.challenge=12345`
2. [ ] **Secrets.** App -> More -> Social Media Leads shows three green ticks (this only shows they are set, not that they are correct).
3. [ ] **Test lead.** https://developers.facebook.com/tools/lead-ads-testing -> choose Page and form -> **Create lead** -> **Track status**. The lead appears in the app with no campaign (test leads have no ad). Delete it in the tool before making another.
4. [ ] **WhatsApp / DMs** (if used): send a message from another account. One lead per sender.
5. [ ] **Real ad:** run one small ad, submit the form, and check the source and campaign name. Try Instagram too.

The **Test** button in the Webhooks dashboard sends a fake ID, so a `failed` row is expected. It only proves delivery.

## C. If something fails

| What you see | Fix |
|---|---|
| Browser check shows `Forbidden` | Verify token differs from the secret |
| Status `pending` in the testing tool | Publish the app (10.3), subscribe the Page (10.7) |
| Nothing in function logs | Same as above, and check 10.6 |
| `401 Bad signature` in logs | Wrong `META_APP_SECRET` |
| `Graph API 190` in the app | Token wrong or expired (10.4) |
| `Graph API 100`, `200` or `403` | Permissions or Leads access (10.4, 10.7) |
| Lead arrives, campaign empty (real ad) | Add `ads_management` and make a new token |

Logs: Supabase -> Edge Functions -> meta-webhook -> Logs. After fixing, tap **Retry** on the failed event.

## D. App problems

| Problem | Fix |
|---|---|
| "setup needed" | Check `assets\config\env.json`, then Run again |
| Invalid API key | Use the publishable key and exact URL |
| Invalid login | User must be Auto Confirmed and have a `profiles` row |
| `Could not find ... team_status` | Run migration 0003 |
| Push 403 / 500 (send-push logs) | Secrets differ / wrong `FCM_SERVICE_ACCOUNT` |
| Build error `25.0.3` | Use JDK 17 |
| Supabase project paused | Open the dashboard and click Restore |

## Before going live
- [ ] Sign-up is OFF; all migrations ran; each employee has a login.
- [ ] Employees gave written consent for location tracking (India's DPDP Act).
- [ ] Location and notifications allowed; battery set to "Unrestricted".
- [ ] Signing key backed up; `git status` shows no keys or `env.json`.
- 