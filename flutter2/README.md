# Daleel AI - flutter2

This is a source copy of the Flutter client and FastAPI backend. The folder is named `flutter2`; the Dart package and app remain `daleel_ai` / Daleel AI so existing imports and platform identifiers keep working. The tracked sample database is included; the backend creates and uses `daleel-local.db` by default.

The public workspace includes paginated sale/rent/land catalogs with removable filter chips and visitor-accessible unit details; account actions require customer sign-in. The staff workspace includes a customer-request inbox with search, status filtering, and server-persisted status updates. Customer contact details in that inbox are returned only from the staff-protected API.

## Run locally on Windows

Start the backend:

```powershell
cd flutter2\backend
python -m venv .venv
.\.venv\Scripts\Activate.ps1
python -m pip install -r requirements.txt
$env:DALEEL_BOOTSTRAP_ADMIN_EMAIL = "admin@example.test"
$env:DALEEL_BOOTSTRAP_ADMIN_PASSWORD = "<choose-a-unique-password-of-at-least-12-characters>"
python -m uvicorn app.main:app --reload --host 0.0.0.0 --port 8000
```

In another PowerShell window:

```powershell
cd flutter2
flutter pub get
flutter run -d chrome
```

Run checks from `flutter2`:

```powershell
flutter analyze
flutter test
```

Run backend tests from `flutter2\backend` with `python -m pytest -q`. Model adapters remain opt-in and are not enabled unless registered and configured locally.
