# Digital Bank Mobile App

Digital Bank Mobile App is a simple iOS app built using Swift and UIKit, it communicates with a demonstration server using REST API utilising the popular Swift networking library, Alamofire.
which provides a simple REST API for testing and prototyping. 

| | | |
|:-------------------------:|:-------------------------:|:-------------------------:|
|<img width="1604"  src="app_image/login.png">  Login Screen |  <img width="1604" src="app_image/account-screen.png"> Account Summary Screen |<img width="1604" src="app_image/atm-search.png"> ATM Search Screen  

## Features
 * Login / Logout
 * Account Summary
 * Dashboard view
 * Update Account using transfer screen
 * Queries using GPS and network
 * Network requests with Alamofire
 * JSON parsing

## Android parity update (SwiftUI)

The app UI now mirrors the Android `digitalbank-mobile-demo` (new look and feel + features). The code lives in
`Digital Bank/SwiftUI/`:

- `Core/` – design tokens (`Theme.swift`, same colours/radii as Android), shared components, API client
  (bearer token + refresh, `Idempotency-Key`, 401 handling), models, repository (`Bank`), display-currency formatting.
- `App/` – `RootView`, tab shell (Home, Accounts, Pay, Plan, ATMs), profile menu, routing, notification deep links.
- `Auth/` – Login, Registration, PIN setup, Server URLs.
- `Home/`, `Accounts/`, `Pay/`, `Plan/`, `More/`, `Notifications/`, `Settings/` – feature screens
  (Send Money, Bill Pay, Transfer, Deposit/Withdraw + cheque OCR, Goals, Budgets & Insights, Recurring, Statements,
  Financial dashboard, Cards, Loans, Disputes, Notifications, Settings, About, legacy loan options/calculator/business flow).

Notes
- Minimum iOS version is now 16.0 (NavigationStack, sheet detents).
- Default server URL is `https://dev.dbankdemo.com/bank/` (same as Android); change it from the cog on the login screen.
- The ATM locator (`ATMViewController`) and `OCRProcessor` are reused unchanged.
- Accessibility identifiers follow the Android test ids (`emailInput`, `passwordInput`, `loginBtn`, `nav_home`, `profile_menu_*`, `logoutButton`, ...).
