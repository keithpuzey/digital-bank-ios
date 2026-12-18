# Extra sign-in methods (OAuth 2, SSO, web sign-in options)

The login screen shows extra buttons when the server offers them (`GET api/v1/auth/options`). An older server has no such endpoint and the buttons stay hidden.

- **Sign in with OAuth 2 / SSO**: `SwiftUI/Auth/MobileSignIn.swift` opens a browser sheet (`ASWebAuthenticationSession`) with PKCE, state and nonce. The sheet returns the `digitalbank://oauth/callback` URL directly (no URL scheme needs to be registered in Info.plist). The code is swapped for tokens, then the token is swapped for the bank bearer token.
- **More sign-in options**: the web sign-in options open in the same kind of sheet. A successful web sign-in redirects to `digitalbank://signin?code=...`; the app swaps that one-time code for the bank token.

The sheet is ephemeral, so it always asks for credentials. Server requirements: the web server build that has `/idp`, `/api/v1/auth/options`, `/oauth2`, `/sso` and `/handoff`. SSO also needs the Keycloak client `digitalbank-mobile`.
