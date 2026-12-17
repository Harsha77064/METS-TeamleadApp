# FieldForce Team Lead

## Handoff files

- [Backend API handoff](docs/README-backend-handoff.md)
- [Team Lead prototype](docs/Prototype-of-team-lead-app.pdf)
- [Android debug APK releases](https://github.com/Venky8097/Fieldforce-teamlead/releases)


A Flutter and Dart frontend based on all 23 states in the Team Lead prototype PDF. The project includes Android and web runners and uses Flutter Material widgets.

## 1. Open and run on Windows

This app works with the shared **METS backend** (FastAPI + PostgreSQL). Start the backend first; by default it listens on `http://localhost:8000`.

```powershell
flutter pub get
flutter run -d chrome --dart-define=API_BASE_URL=http://localhost:8000/api/v1
```

`API_BASE_URL` must end in `/api/v1`. Without it the app uses `http://localhost:8000/api/v1`. For a phone or a deployed build, pass the server's HTTPS address, for example `--dart-define=API_BASE_URL=https://api.example.com/api/v1`. An Android emulator reaches your computer at `http://10.0.2.2:8000/api/v1`.

Use Flutter **3.50.1 or later** and Dart **3.14 or later**.

**Sign in** with a Team Lead ID and password created by an admin in the Admin dashboard. On the demo database, `TL-2041` uses the demo password listed in the backend's `app/seed.py`; change it before real use. Then capture a selfie: the server checks it and starts the session. Only Team Lead accounts can use this app.

The session is saved on the device, so reopening the app signs you in again until you log out or the session expires.

For Android: `flutter build apk --dart-define=API_BASE_URL=https://your-server/api/v1`. For web: `flutter build web --dart-define=API_BASE_URL=...` and serve `build/web`.

## 2. Project files and code flow

| File | What it does |
| --- | --- |
| lib/api.dart | Backend client: base URL, sign-in (password, then selfie), token storage, automatic token refresh, error messages. |
| lib/main.dart | Entry point, session restore, five-tab navigation, pull-to-refresh, logout. |
| lib/models.dart | Typed models for the server's JSON and `FieldForceData`, which loads the dashboard, team, visits, targets and monthly performance and sends review decisions and payroll recommendations. |
| lib/auth.dart | Sign-in form and face verification against the server. |
| lib/face_camera.dart | Live camera preview, selfie capture, retake and camera error handling. |
| lib/field_work_data.dart | The lead's own shift (check-in/out with selfie and GPS), live GPS upload and own visits. |
| lib/overview.dart | Home, team filters, team map, employee detail, profile. |
| lib/reviews.dart | Review tabs, visit details with photos, correction/rejection/escalation forms, audit history. |
| lib/performance.dart | Team targets, monthly performance and payroll recommendations. |
| lib/ui.dart | Colors, theme, buttons, cards, status chips, progress bars and the schematic map. |
| test/ | Tests run against an in-memory fake backend (`test/fake_backend.dart`). |

`main()` starts `FieldForceApp`, which restores a saved session or shows sign-in. `TeamLeadShell` creates `FieldForceData` and `FieldWorkData`, loads everything from the server, and reloads when the app returns to the foreground or the user pulls down to refresh.

## API routes used

| Screen | Routes |
| --- | --- |
| Sign-in | `POST /auth/login`, `POST /auth/face`, `POST /auth/refresh`, `POST /auth/logout`, `GET /auth/me` |
| Home, Team, map | `GET /dashboard/team-lead`, `GET /teams/{id}/members`, `GET /attendance/team` |
| Reviews | `GET /visits?scope=team`, `POST /approvals/{visit}/{approve, request-correction, reject, escalate}` |
| Targets, payroll | `GET /targets/achievement`, `GET /reports/performance`, `POST /payroll/recommendations` |
| My field work | `GET /attendance/active`, `GET /attendance/my-history`, `POST /attendance/check-in`, `POST /attendance/check-out`, `POST /tracking/location`, `GET/POST /visits` |

Review decisions send the visit's `version`; if someone else changed the visit first, the app shows the message and reloads. Visit photos load from short-lived signed links.

## 3. Screen-to-code mapping

| PDF page | Screen or state | Open it from |
| --- | --- | --- |
| 1 | Login | App start |
| 2 | Face verification | Continue to face check |
| 3 | Face matched, role confirmed | Verify and sign in |
| 4 | Face not matched | Server returns no match → Retake selfie |
| 5 | Home | After a successful face check |
| 6 | My team | Team tab |
| 7 | Team map | Home → Team map or My team → Map |
| 8 | Employee detail | My team → an employee |
| 9 | Pending reviews | Reviews tab or Home → Review pending visits |
| 10 | Review a visit | Reviews → a pending visit |
| 11 | Approved with audit history | Open an eligible pending visit → Approve |
| 12 | Request correction | Open a pending visit → Request correction |
| 13 | Correction requested | Select a reason, add details, and send back |
| 14 | Reject a visit | Open a pending visit → Reject |
| 15 | Rejected | Select a reason, add details, and reject |
| 16 | Flagged visit | Home → Needs your attention, or a flagged visit in Reviews |
| 17 | Escalate to Admin | Flagged visit → Escalate to Admin |
| 18 | Escalated | Select a reason, add details, and send |
| 19 | Team targets | Performance tab or Home → Targets |
| 20 | Monthly performance | Team targets → Verify monthly performance, or Home → Payroll |
| 21 | Verify and recommend | Monthly performance → an employee |
| 22 | Recommendation submitted | Submit recommendation |
| 23 | Profile | Profile tab |

The buttons on a visit follow the server's `allowed_actions`: a flagged visit can't be approved by a Team Lead, only sent back, rejected or escalated to Admin. **Hold for review** and **Recommend with a change** need remarks. A submitted recommendation opens read-only.

## 4. Team Lead field work

1. On **Home**, in **My field work**, select **Check in**.
2. Start the camera, capture a selfie, capture a fresh GPS location and confirm. The server checks the selfie and opens the shift.
3. While checked in and the app is open, GPS updates are sent to the server about every 30 seconds, so Admin and the live map see your position. Check out the same way.
4. In **My visits**, select **Add field visit**. Enter the outlet, purpose and details, capture a selfie and GPS location, then save. The visit is sent to Admin for approval.
5. **Profile** links to **My attendance report** and **Employee attendance history**, both read from the server.

On Chrome, camera and location access require localhost or HTTPS and browser permission.

## 5. Notes

- The backend's face check is a stub that accepts any selfie until a real face provider is configured on the server. The app needs no change when that happens.
- Tokens are kept with `shared_preferences`. For production Android builds, consider moving them to encrypted storage (for example `flutter_secure_storage`).
- The Android manifest allows internet access. Use an HTTPS server address for release builds; Android blocks plain HTTP by default.

## 6. Verify after making changes

```powershell
dart format lib test
flutter analyze
flutter test
flutter build web
```
