# SETUP

Follow the parts in order and tick each box. Parts 1-7 give a working app. Parts 8-11 are extras. Part 10 is for Meta (Facebook) leads.

Health check (PowerShell, in the project folder): `powershell -ExecutionPolicy Bypass -File scripts\check-setup.ps1`

---

## Part 1 - Tools on your PC
- [x] Flutter SDK (stable): `flutter --version`
- [x] Android Studio with SDK and Platform-Tools
- [x] `flutter doctor --android-licenses`, then `flutter doctor` shows no red X for Android
- [x] Git: `git --version`
- [x] JDK 17, set in `android\gradle.properties` (`org.gradle.java.home`). Java 24/25 breaks the build with `25.0.3`.

## Part 2 - Supabase database
- [x] supabase.com -> **New project** (India: Mumbai). Save the database password.
- [x] **SQL Editor**: run each file in `supabase/migrations/` once, in order `0001` to `0005`.
- [x] Check it (expect `1` and `true`):
```sql
select (select count(*) from public.app_settings) as settings_rows,
       exists (select 1 from information_schema.columns
               where table_schema='public' and table_name='tasks' and column_name='is_deleted') as soft_delete_ready;
```
- [x] **Authentication -> Sign In / Providers**: turn OFF "Allow new users to sign up".

## Part 3 - First admin
- [x] **Authentication -> Users -> Create new user**, with **Auto Confirm User** ticked.
- [x] Make that user the admin:
```sql
insert into public.profiles (id, full_name, email, role)
select id, 'Owner Name', email, 'admin' from auth.users where email = 'owner@example.com';
```

## Part 4 - App keys
- [x] Supabase -> Project Settings -> API Keys: copy the **Project URL** and **Publishable key**.
- [x] `Copy-Item env.json.example assets\config\env.json`, then fill in both values.
- [x] `git status` must not list `env.json`. Never put the secret key in the app.

## Part 5 - Run the app
```powershell
flutter pub get
flutter analyze
flutter run --release
```
- [x] Emulator: API 34 or 35 with Google Play.
- [ ] Phone: tap **Build number** 7 times, turn on **USB debugging** (Oppo/Realme also **Install via USB**).

## Part 6 - Employee accounts
- [x] Edge Functions -> Deploy via Editor -> `manage-employee` (paste `supabase/functions/manage-employee/index.ts`), **Verify JWT OFF**.
- [x] In the app: **More -> Employees -> Add employee**, then sign in as them on a second device.

## Part 7 - Attendance and location
Only the admin marks attendance. Location is shared only while the employee is on duty. See Testing below.

## Part 8 - Push notifications (optional, Android)
- [x] Firebase: add an Android app with package `com.lediha.lediha_crm`; put `google-services.json` in `android/app/`.
- [x] Firebase -> Project settings -> Service accounts: generate a private key (never commit it). Cloud Messaging API (V1) must be Enabled.
- [x] Supabase secrets: `PUSH_WEBHOOK_SECRET` (any long random text) and `FCM_SERVICE_ACCOUNT` (the whole JSON file).
- [x] Deploy function `send-push`, **Verify JWT OFF**.
- [x] SQL Editor, once (`YOUR_REF` is your project code, see Part 10 Step 1; the second value equals `PUSH_WEBHOOK_SECRET`):
```sql
insert into private.push_settings (id, function_url, secret)
values (1, 'https://YOUR_REF.supabase.co/functions/v1/send-push', 'THE_SAME_RANDOM_TEXT')
on conflict (id) do update set function_url = excluded.function_url, secret = excluded.secret;
```

## Part 9 - Import leads from CSV
- [x] **More -> Import leads (CSV)**. Required columns: `name`, `phone`. Save as **CSV UTF-8** with phone formatted as Text.

---

## Part 10 - Meta leads (Facebook, Instagram, WhatsApp)

A click on an ad does **not** create a lead. The person must submit a form (**Instant Form**) or send a message.

Meta changes menu names often. If you cannot find one, use the search box on that page.

### Values you will need
Make a private note on your PC and fill it as you go. **Never put it in Git.** Wherever you see CAPITALS in braces, such as `{PAGE_ID}`, replace the whole thing, braces included, with your value. If your Page ID is `123456`, then `{PAGE_ID}/subscribed_apps` becomes `123456/subscribed_apps`.

| Name | What it is | You get it in |
|---|---|---|
| `{REF}` | Supabase project code | Step 1 |
| `{VERIFY_TOKEN}` | a password you invent | Step 2 |
| `{APP_SECRET}` | Meta app password | Step 5 |
| `{SYSTEM_TOKEN}` | long-lasting token | Step 7 |
| `{PAGE_ID}` | your Facebook Page number | Step 8 |
| `{PAGE_TOKEN}` | token for that Page | Step 8 |

**First:** open https://business.facebook.com -> **All tools** -> **Leads Center**, download your existing leads as CSV and import them (Part 9). Meta keeps them only for about 90 days.

### Step 1 - Find {REF}
- [ ] Open https://supabase.com/dashboard and open your project.
- [ ] Look at the browser address: `https://supabase.com/dashboard/project/abcdxyz`. Here `abcdxyz` is `{REF}`.
- [ ] Your webhook address is `https://{REF}.supabase.co/functions/v1/meta-webhook`. Save it in your note.

### Step 2 - Deploy the function
- [ ] In Supabase, left menu -> **Edge Functions** -> open `meta-webhook` (or **Deploy a new function** -> **Via Editor**, name it `meta-webhook`).
- [ ] Delete the old code, paste the whole updated `index.ts`, click **Deploy**.
- [ ] In the function's **Details** / **Settings**, turn **Verify JWT OFF**.
- [ ] Invent `{VERIFY_TOKEN}`: any long text without spaces, letters and numbers only. Write it in your note.

### Step 3 - Check your business accounts
- [ ] Open https://business.facebook.com/settings. The top must show **Ledihatvs - Business portfolio**.
- [x] **Business overview -> Business assets** has the tabs Ad accounts, Pages, Instagram accounts, WhatsApp accounts.
- [ ] Under **Needs your attention -> Add yourself to ledihatv**, click **Get access**.
- [ ] Run your lead ads from the `ledihatv` ad account.

### Step 4 - Open your Meta app
- [ ] Open https://developers.facebook.com/apps and click your app.
- [ ] **App settings -> Basic**: the business portfolio shown is the one from Step 3.

### Step 5 - Basic settings and {APP_SECRET}
Stay on **App settings -> Basic**.
- [ ] **App secret** -> **Show** -> copy it into your note.
- [ ] **Privacy policy URL**: a public web page saying what data you collect (name, phone), why, and how to ask for deletion. A published Google Sites page works.
- [ ] Add the **App icon** (512 to 1024 px) and a **Category**. Click **Save changes**.
- [ ] Click **Publish** (left menu, or the switch at the top). Fix anything it lists. An unpublished app does not receive real leads.

### Step 6 - System user
- [x] **Settings -> Users -> System users**: `LedihaTvApp` exists with **Admin access**.
- [x] Under **Assigned assets**, Page `Ledihatv` has **Full access**.
- [ ] Scroll down the same list and check that the `ledihatv` ad account and your app are there. If one is missing, assign it (WhatsApp account too, if used).

### Step 7 - Create {SYSTEM_TOKEN}
**Current status: your token request is waiting for approval.**
- [ ] On the `LedihaTvApp` screen, click **See Details** to see the request.
- [ ] Ask **another admin with full control** of Ledihatvs (check **Users -> People**) to open the request from their Facebook notification, email or Business settings, and approve it. You cannot approve your own.
- [ ] After approval, do the steps below. To keep going while you wait, use Step 7B.

- [ ] On the same system user click **Generate new token** and choose your app.
- [ ] Expiration: **Never**.
- [ ] Tick: `leads_retrieval`, `pages_show_list`, `pages_read_engagement`, `pages_manage_metadata`, `pages_manage_ads`, `ads_management`.
    - Messenger: also `pages_messaging`
    - Instagram messages: also `instagram_basic`, `instagram_manage_messages`
    - WhatsApp: also `whatsapp_business_management`, `whatsapp_business_messaging`
- [ ] Generate, then **copy it at once** into your note. It may not be shown again.
- If a permission is missing from the list, add it to your app first (App Dashboard -> **Use cases** -> **Customize**, or **App Review -> Permissions and features**).

### Step 7B - While waiting for approval (skip if Step 7 works)
Use your own login. You must have full control of the Page.
- [ ] Open https://developers.facebook.com/tools/explorer, choose your app, choose **User Token**, add the permissions listed in Step 7, click **Generate Access Token**.
- [ ] Copy it into https://developers.facebook.com/tools/debug/accesstoken -> **Debug** -> **Extend Access Token**. Copy the new long token.
- [ ] Use this long token wherever Step 8 says `{SYSTEM_TOKEN}`.
- [ ] Check the resulting `{PAGE_TOKEN}` in the same debugger: **Expires** should say **Never**. It can still stop working if you change your password or lose Page access, so switch to the system user token after approval.

### Step 8 - Get {PAGE_ID} and {PAGE_TOKEN}
- [ ] Open https://developers.facebook.com/tools/explorer
- [ ] On the right, **Meta App**: choose your app.
- [ ] In the **Access Token** box, delete what is there and paste `{SYSTEM_TOKEN}`. Do not click "Generate Access Token".
- [ ] At the top, set the method to **GET**, type `me/accounts` in the box beside it, click **Submit**.
- [ ] The answer looks like this:
```json
{ "data": [ { "access_token": "EAAG...", "name": "Your Page Name", "id": "123456789012345" } ] }
```
- [ ] Under **your Page's name**: `id` is `{PAGE_ID}` and `access_token` is `{PAGE_TOKEN}`. Copy both.
- Empty `data: []` means the Page was not assigned in Step 6.

### Step 9 - Save the secrets in Supabase
Supabase -> **Edge Functions** -> **Secrets**. Add or replace these three (names exactly as written):

| Name | Value |
|---|---|
| `META_VERIFY_TOKEN` | `{VERIFY_TOKEN}` |
| `META_APP_SECRET` | `{APP_SECRET}` |
| `META_PAGE_ACCESS_TOKEN` | `{PAGE_TOKEN}` (not the system token) |

- [ ] All three saved.

### Step 10 - Connect the webhook
- [ ] App Dashboard -> **Webhooks** (left menu; in some apps it is under **Use cases -> Customize**).
- [ ] In the dropdown choose **Page** (not User).
- [ ] **Callback URL**: `https://{REF}.supabase.co/functions/v1/meta-webhook`
- [ ] **Verify token**: `{VERIFY_TOKEN}`
- [ ] Click **Verify and save**. An error means Step 2 or Step 9 is wrong.
- [ ] In the field list find `leadgen` and click **Subscribe** (also `messages` for Messenger).

### Step 11 - Connect your Page to the app
Step 10 tells Meta **where** to send. This step tells it **which Page** to send.
- [ ] Back in the Graph API Explorer, replace the Access Token with `{PAGE_TOKEN}`.
- [ ] Method **POST**, address `{PAGE_ID}/subscribed_apps?subscribed_fields=leadgen` -> **Submit**. You should see `"success": true`. For Messenger use `leadgen,messages`.
- [ ] Method **GET**, address `{PAGE_ID}/subscribed_apps` -> **Submit**. Your app name is listed.

### Step 12 - Allow your app to read leads
- [ ] https://business.facebook.com/settings -> scroll the left menu down, below **Business assets** -> **Integrations -> Leads access**.
- [ ] Select your Page -> **CRMs** tab -> **Assign CRMs** -> choose your app.

### Step 13 - Create the ad correctly
- [ ] https://adsmanager.facebook.com -> **Create** -> objective **Leads**.
- [ ] At ad set level, **Conversion location: Instant forms**. Choose your Page.
- [ ] At ad level, **Create form**: add **Full name** and **Phone number**. Custom question field names, if used: `tv_brand`, `tv_model`, `tv_issue`.
- [ ] Publish the form and the ad.

Now do **Testing B** at the end of this file.

### Step 14 - Only if you use WhatsApp or Instagram messages
**WhatsApp**
- [ ] Your number must be on the **Cloud API** (or Coexistence), not only the normal WhatsApp Business app.
- [ ] App Dashboard -> **WhatsApp -> API Setup**: copy the **WhatsApp Business Account ID** (`{WABA_ID}`).
- [ ] **WhatsApp -> Configuration**: enter the same Callback URL and Verify token, then subscribe `messages`.
- [ ] Graph API Explorer with `{SYSTEM_TOKEN}`: **POST** `{WABA_ID}/subscribed_apps`.
- [ ] Your click-to-WhatsApp ad uses this same number.

**Instagram messages**
- [ ] Your Instagram account is professional and linked to the Page.
- [ ] Instagram app -> **Settings** -> **Messages** -> allow access to messages for connected tools.
- [ ] App Dashboard -> **Webhooks** -> choose **Instagram** -> same URL and token -> subscribe `messages`.

### If real leads fail but test leads work
- [ ] If the error is about permission: complete **Business verification** (Business settings -> Security Center) and request **App Review** (App Dashboard) for the permissions in Step 7.

---

## Part 11 - Backups
- [x] Export regularly: **More -> Export All Data (CSV)** and keep copies safe. The free Supabase plan has no backups.
- [x] Optional nightly backup: add `schedule: - cron: "30 20 * * *"` under `on:` in `.github/workflows/nightly-backup.yml` and add GitHub secrets `SUPABASE_URL`, `SUPABASE_SECRET_KEY`.
- [x] Optional cleanup: `select public.prune_old_location_pings(90);`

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
   `https://{REF}.supabase.co/functions/v1/meta-webhook?hub.mode=subscribe&hub.verify_token={VERIFY_TOKEN}&hub.challenge=12345`
2. [ ] **Secrets.** App -> More -> Social Media Leads shows three green ticks (this only shows they are set, not that they are correct).
3. [ ] **Test lead.** https://developers.facebook.com/tools/lead-ads-testing -> choose Page and form -> **Create lead** -> **Track status**. The lead appears in the app with no campaign (test leads have no ad). Delete it in the tool before making another.
4. [ ] **WhatsApp / DMs** (if used): send a message from another account. One lead per sender.
5. [ ] **Real ad:** run one small ad, submit the form, and check the source and campaign name. Try Instagram too.

The **Test** button in the Webhooks dashboard sends a fake ID, so a `failed` row is expected. It only proves delivery.

## C. If something fails

| What you see | Fix |
|---|---|
| Browser check shows `Forbidden` | Verify token differs from the secret |
| Status `pending` in the testing tool | Publish the app (Step 5), subscribe the Page (Step 11) |
| Nothing in function logs | Same as above, and check Step 10 |
| `401 Bad signature` in logs | Wrong `META_APP_SECRET` |
| `Graph API 190` in the app | Token wrong or expired (Steps 7-9) |
| `Graph API 100`, `200` or `403` | Permissions or Leads access (Steps 7, 11, 12) |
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