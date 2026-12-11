//
//  AuthFlow.swift
//  Digital Bank
//
//  Signed-out screens: Login, Registration, PIN setup, Server URLs.
//

import SwiftUI
import LocalAuthentication

enum AuthRoute: Hashable {
    case register
    case pin
    case serverUrls
}

struct AuthFlow: View {
    @State private var path: [AuthRoute] = []

    var body: some View {
        NavigationStack(path: $path) {
            LoginView(path: $path)
                .navigationDestination(for: AuthRoute.self) { route in
                    switch route {
                    case .register: RegistrationView(path: $path)
                    case .pin: PinSetupView(onDone: { path = [] })
                    case .serverUrls: ServerUrlsView()
                    }
                }
        }
    }
}

// MARK: - Login

struct LoginView: View {
    @EnvironmentObject private var app: AppState
    @Binding var path: [AuthRoute]

    @State private var email = "jsmith@demo.io"
    @State private var password = "Demo123!"
    @State private var busy = false

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                HStack {
                    Spacer()
                    Button {
                        path.append(.serverUrls)
                    } label: {
                        Image(systemName: "gearshape")
                            .font(.system(size: 20))
                            .foregroundColor(DB.onSurfaceVariant)
                            .frame(width: 44, height: 44)
                    }
                    .accessibilityLabel("Server URLs")
                    .accessibilityIdentifier("cogIcon")
                }

                Image("dblogo")
                    .resizable()
                    .scaledToFit()
                    .frame(height: 72)
                    .padding(.top, 8)
                    .accessibilityHidden(true)

                Text("Welcome back")
                    .font(.system(size: 26, weight: .bold))
                    .foregroundColor(DB.onSurface)
                    .padding(.top, 16)
                    .accessibilityIdentifier("login_title")
                Text("Sign in to Digital Bank")
                    .dbCaption()
                    .padding(.top, 2)
                    .accessibilityIdentifier("login_subtitle")

                VStack(spacing: 14) {
                    DBTextField(label: "User name", text: $email, placeholder: "Enter User Name",
                                keyboard: .emailAddress, capitalization: .never, id: "emailInput")
                    DBTextField(label: "Password", text: $password, placeholder: "Enter Password",
                                secure: true, id: "passwordInput")

                    Button {
                        Task { await login(email: email, password: password) }
                    } label: {
                        if busy { ProgressView().tint(DB.onPrimary) } else { Text("Login") }
                    }
                    .buttonStyle(.dbPrimary)
                    .disabled(busy)
                    .accessibilityIdentifier("loginBtn")

                    Button {
                        biometricLogin()
                    } label: {
                        Image(systemName: "touchid")
                            .font(.system(size: 30))
                            .foregroundColor(DB.primary)
                            .frame(width: 56, height: 56)
                    }
                    .accessibilityLabel("Sign in with fingerprint")
                    .accessibilityIdentifier("biometricBtn")
                }
                .padding(18)
                .dbCard()
                .padding(.top, 24)
                .accessibilityIdentifier("login_card")

                Button("Enable PIN") { path.append(.pin) }
                    .font(.system(size: 14, weight: .bold))
                    .foregroundColor(DB.primary)
                    .padding(.top, 20)
                    .accessibilityIdentifier("enablePinText")

                Button("Don't have an account? Sign Up Here!") { path.append(.register) }
                    .font(.system(size: 14, weight: .bold))
                    .foregroundColor(DB.primary)
                    .padding(.top, 12)
                    .accessibilityIdentifier("registerTV")

                Text("Version \(AppConfig.appVersion)")
                    .dbCaption()
                    .padding(.top, 24)
                    .accessibilityIdentifier("versionTextView")
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 32)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(DB.background.ignoresSafeArea())
        .navigationBarHidden(true)
    }

    // MARK: Actions

    private func biometricLogin() {
        let context = LAContext()
        var error: NSError?
        guard context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: &error) else {
            app.showToast("Biometric authentication is not available.")
            return
        }
        context.evaluatePolicy(.deviceOwnerAuthenticationWithBiometrics,
                               localizedReason: "Authenticate with your biometrics to log in") { success, _ in
            DispatchQueue.main.async {
                if success {
                    email = "nsmith@demo.io"
                    password = "Demo123!"
                    Task { await login(email: "nsmith@demo.io", password: "Demo123!") }
                } else {
                    app.showToast("Biometric authentication failed. Try again.")
                }
            }
        }
    }

    private func isValidEmail(_ text: String) -> Bool {
        text.range(of: "^[A-Z0-9a-z._%+-]+@[A-Za-z0-9.-]+\\.[A-Za-z]{2,64}$", options: .regularExpression) != nil
    }

    private func login(email: String, password: String) async {
        let user = email.trimmingCharacters(in: .whitespaces)
        if user.isEmpty { app.showToast("Your email is required."); return }
        if !isValidEmail(user) { app.showToast("Invalid email"); return }
        if password.isEmpty { app.showToast("Password required"); return }
        if password.count < 8 { app.showToast("Password must be at least 8 characters long."); return }

        busy = true
        defer { busy = false }

        switch await Bank.login(username: user, password: password) {
        case .failure(let error):
            app.showToast(error.message)
            if error.httpCode != nil {
                self.email = ""
                self.password = ""
            }
        case .success(let auth):
            guard SessionStore.shared.store(auth) else {
                app.showToast("Error. Login Failed")
                return
            }
            SessionStore.shared.saveUsername(user)
            switch await Bank.currentUser() {
            case .success(let current):
                SessionStore.shared.saveUser(id: current.id, username: current.username ?? user)
                app.signedIn()
            case .failure(let error):
                if !error.isSessionExpired {
                    SessionStore.shared.clear()
                    app.showToast(error.message)
                }
            }
        }
    }
}

// MARK: - Registration

struct RegistrationView: View {
    @EnvironmentObject private var app: AppState
    @Binding var path: [AuthRoute]

    @State private var title: String? = "Mr"
    @State private var firstName = ""
    @State private var lastName = ""
    @State private var gender = "M"
    @State private var dob: Date = Calendar.current.date(byAdding: .year, value: -30, to: Date()) ?? Date()
    @State private var dobPicked = false
    @State private var ssn = ""
    @State private var email = ""
    @State private var password = ""
    @State private var address = ""
    @State private var region = ""
    @State private var locality = ""
    @State private var postalCode = ""
    @State private var country = ""
    @State private var homePhone = ""
    @State private var mobilePhone = ""
    @State private var workPhone = ""
    @State private var agreed = false
    @State private var busy = false
    @State private var errorMessage: String?

    private let titles = ["Mr", "Mrs", "Other"]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text("Create a new account")
                    .font(.system(size: 22, weight: .bold))
                    .foregroundColor(DB.onSurface)

                DBPicker(label: "Title", options: titles.map { PickerOption(value: $0, title: $0) },
                         selection: $title, id: "titleSpinner")
                DBTextField(label: "First Name", text: $firstName, placeholder: "First Name",
                            capitalization: .words, id: "FnameInput")
                DBTextField(label: "Last Name", text: $lastName, placeholder: "Last Name",
                            capitalization: .words, id: "LnameInput")

                VStack(alignment: .leading, spacing: 6) {
                    Text("Gender").font(.system(size: 13, weight: .bold)).foregroundColor(DB.onSurfaceVariant)
                    DBSegmented(options: [PickerOption(value: "M", title: "Male"), PickerOption(value: "F", title: "Female")],
                                selection: $gender, idPrefix: "gender")
                }

                VStack(alignment: .leading, spacing: 6) {
                    Text("Date of Birth").font(.system(size: 13, weight: .bold)).foregroundColor(DB.onSurfaceVariant)
                    DatePicker("Date of Birth", selection: Binding(get: { dob }, set: { dob = $0; dobPicked = true }),
                               in: ...Date(), displayedComponents: .date)
                        .labelsHidden()
                        .datePickerStyle(.compact)
                        .accessibilityIdentifier("dobInput")
                        .frame(maxWidth: .infinity, alignment: .leading)
                }

                DBTextField(label: "Social Security Number", text: $ssn, placeholder: "xxxxxxxxx",
                            keyboard: .numberPad, id: "ssnInput")
                DBTextField(label: "Email", text: $email, placeholder: "Email", keyboard: .emailAddress,
                            capitalization: .never, id: "emailInput")
                DBTextField(label: "Password", text: $password, placeholder: "Password", secure: true, id: "passwordInput")
                DBTextField(label: "Address", text: $address, placeholder: "Address", capitalization: .words, id: "addressInput")
                DBTextField(label: "Region", text: $region, placeholder: "Region", capitalization: .words, id: "regionInput")
                DBTextField(label: "Locality", text: $locality, placeholder: "Locality", capitalization: .words, id: "localityInput")
                DBTextField(label: "Postal Code", text: $postalCode, placeholder: "Postal Code",
                            capitalization: .characters, id: "zipCodeInput")
                DBTextField(label: "Country", text: $country, placeholder: "Country", capitalization: .words, id: "countryInput")
                DBTextField(label: "Home Phone", text: $homePhone, placeholder: "### ### ####",
                            keyboard: .phonePad, id: "homephoneInput")
                DBTextField(label: "Mobile Phone", text: $mobilePhone, placeholder: "### ### ####",
                            keyboard: .phonePad, id: "mobilephoneInput")
                DBTextField(label: "Work Phone", text: $workPhone, placeholder: "### ### ####",
                            keyboard: .phonePad, id: "workphoneInput")

                Toggle("Agree to Terms and Conditions", isOn: $agreed)
                    .tint(DB.primary)
                    .font(.system(size: 14))
                    .accessibilityIdentifier("agreeCheckBox")

                Button {
                    Task { await register() }
                } label: {
                    if busy { ProgressView().tint(DB.onPrimary) } else { Text("Register") }
                }
                .buttonStyle(.dbPrimary)
                .disabled(busy)
                .accessibilityIdentifier("regBtn")

                Button("Cancel") { path = [] }
                    .buttonStyle(.dbSecondary)
                    .accessibilityIdentifier("cancelBtn")
            }
            .padding(DB.screenPadding)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(DB.background.ignoresSafeArea())
        .navigationTitle("Register")
        .navigationBarTitleDisplayMode(.inline)
        .alert("Error", isPresented: Binding(get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(errorMessage ?? "")
        }
    }

    private func formatSSN(_ text: String) -> String {
        let digits = text.filter { $0.isNumber }
        guard digits.count == 9 else { return text }
        let a = digits.prefix(3)
        let b = digits.dropFirst(3).prefix(2)
        let c = digits.dropFirst(5)
        return "\(a)-\(b)-\(c)"
    }

    private func dobText() -> String {
        guard dobPicked else { return "" }
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "MM/dd/yyyy"
        return f.string(from: dob)
    }

    private func isValidEmail(_ text: String) -> Bool {
        text.range(of: "^[A-Z0-9a-z._%+-]+@[A-Za-z0-9.-]+\\.[A-Za-z]{2,64}$", options: .regularExpression) != nil
    }

    private func register() async {
        let trimmedEmail = email.trimmingCharacters(in: .whitespaces)
        let checks: [(Bool, String)] = [
            (firstName.trimmingCharacters(in: .whitespaces).isEmpty, "Your First name is required."),
            (lastName.trimmingCharacters(in: .whitespaces).isEmpty, "Your Last name is required."),
            (trimmedEmail.isEmpty, "Your email is required."),
            (!trimmedEmail.isEmpty && !isValidEmail(trimmedEmail), "Invalid email"),
            (password.isEmpty, "Password required"),
            (!password.isEmpty && password.count < 8, "Create a password at least 8 characters long."),
            (dobText().isEmpty, "Your Date Of Birth is Required"),
            (address.isEmpty, "Your Address is Required"),
            (locality.isEmpty, "Your Locality is Required"),
            (region.isEmpty, "Your Region is Required"),
            (postalCode.isEmpty, "Your Post Code is Required"),
            (country.isEmpty, "Your Country is Required"),
            (homePhone.isEmpty, "Your Home Phone is Required"),
            (mobilePhone.isEmpty, "Your Mobile Phone is Required"),
            (workPhone.isEmpty, "Your Work Phone is Required"),
            (!agreed, "Please agree to the Terms and Conditions.")
        ]
        if let failed = checks.first(where: { $0.0 }) {
            app.showToast(failed.1)
            return
        }

        let request = RegistrationRequest(
            title: title ?? "Mr", firstName: firstName, lastName: lastName, gender: gender, dob: dobText(),
            ssn: formatSSN(ssn), emailAddress: trimmedEmail, password: password, address: address,
            locality: locality, region: region, postalCode: postalCode, country: country,
            homePhone: homePhone, mobilePhone: mobilePhone, workPhone: workPhone)

        busy = true
        defer { busy = false }

        switch await Bank.register(request) {
        case .failure(let error):
            errorMessage = error.httpCode == 406
                ? (error.message.isEmpty ? "An account with this email address or SSN already exists." : error.message)
                : error.message
        case .success:
            app.showToast("Registration successful")
            // Log in as the new user and create their demo data with that user's token (session not touched).
            if case .success(let auth) = await Bank.login(username: trimmedEmail, password: password),
               let token = auth.authToken {
                switch await Bank.createDemoData(authorization: "Bearer \(token)") {
                case .success: app.showToast("Data creation successful")
                case .failure(let error): app.showToast(error.message)
                }
            }
            path = []
        }
    }
}

// MARK: - PIN setup

enum PinStore {
    private static let service = "xyz.digitalbank.demo.pin"
    private static let account = "user_pin"

    static func save(_ pin: String) {
        let base: [String: Any] = [kSecClass as String: kSecClassGenericPassword,
                                   kSecAttrService as String: service,
                                   kSecAttrAccount as String: account]
        SecItemDelete(base as CFDictionary)
        var item = base
        item[kSecValueData as String] = Data(pin.utf8)
        item[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        SecItemAdd(item as CFDictionary, nil)
    }
}

struct PinSetupView: View {
    @EnvironmentObject private var app: AppState
    @Environment(\.dismiss) private var dismiss
    var onDone: (() -> Void)?

    @State private var pin = ""
    @State private var firstPin: String?
    private let length = 6

    var body: some View {
        VStack(spacing: 20) {
            Text(firstPin == nil ? "Create your PIN" : "Confirm your PIN")
                .font(.system(size: 24, weight: .bold))
                .foregroundColor(DB.onSurface)
                .padding(.top, 24)
                .accessibilityIdentifier("titleText")
            Text("Choose a 6-digit PIN to secure your account on this device.")
                .dbCaption()
                .multilineTextAlignment(.center)
                .padding(.horizontal, 24)

            HStack(spacing: 14) {
                ForEach(0..<length, id: \.self) { index in
                    Circle()
                        .fill(index < pin.count ? DB.primary : Color.clear)
                        .overlay(Circle().stroke(index < pin.count ? DB.primary : DB.outlineStrong, lineWidth: 2))
                        .frame(width: 16, height: 16)
                }
            }
            .padding(.vertical, 12)
            .accessibilityIdentifier("pinDots")

            VStack(spacing: 12) {
                ForEach([["1", "2", "3"], ["4", "5", "6"], ["7", "8", "9"]], id: \.self) { row in
                    HStack(spacing: 12) {
                        ForEach(row, id: \.self) { digit in key(digit) }
                    }
                }
                HStack(spacing: 12) {
                    Color.clear.frame(width: 76, height: 56)
                    key("0")
                    Button {
                        if !pin.isEmpty { pin.removeLast() }
                    } label: {
                        Image(systemName: "delete.left")
                            .font(.system(size: 20))
                            .foregroundColor(DB.onSurface)
                            .frame(width: 76, height: 56)
                    }
                    .accessibilityLabel("Delete digit")
                    .accessibilityIdentifier("deleteBtn")
                }
            }
            .padding(.top, 8)
            Spacer()
        }
        .frame(maxWidth: .infinity)
        .background(DB.background.ignoresSafeArea())
        .navigationTitle("PIN")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func key(_ digit: String) -> some View {
        Button {
            guard pin.count < length else { return }
            pin += digit
            if pin.count == length { handlePin() }
        } label: {
            Text(digit)
                .font(.system(size: 24, weight: .semibold))
                .foregroundColor(DB.onSurface)
                .frame(width: 76, height: 56)
                .background(DB.surface)
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(DB.outline, lineWidth: 1))
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("pinKey_\(digit)")
    }

    private func handlePin() {
        if let first = firstPin {
            if first == pin {
                PinStore.save(pin)
                app.showToast("PIN Enabled ✅")
                if let onDone = onDone { onDone() } else { dismiss() }
            } else {
                app.showToast("PINs do not match")
                firstPin = nil
                pin = ""
            }
        } else {
            firstPin = pin
            pin = ""
        }
    }
}

// MARK: - Server URLs

struct ServerUrlsView: View {
    @EnvironmentObject private var app: AppState
    @Environment(\.dismiss) private var dismiss

    @State private var baseUrl = AppConfig.baseURL
    @State private var mockUrl = AppConfig.mockURL

    var body: some View {
        ScreenScroll {
            Text("Server URLs").font(.system(size: 22, weight: .bold)).foregroundColor(DB.onSurface)
                .padding(.bottom, 8)
                .accessibilityIdentifier("constants_title")
            Text("The configuration screen is only required when using a custom Digital Bank host / Mock service. These settings do not normally need to be changed.")
                .dbCaption()
                .padding(.bottom, 16)
                .accessibilityIdentifier("ConfigDescription")

            VStack(spacing: 14) {
                DBTextField(label: "Digital Bank URL:", text: $baseUrl, placeholder: "https://",
                            keyboard: .URL, capitalization: .never, id: "editTextBaseUrl")
                DBTextField(label: "Mock URL:", text: $mockUrl, placeholder: "https://",
                            keyboard: .URL, capitalization: .never, id: "editTextMockUrl")
            }

            VStack(spacing: 10) {
                Button("Save Changes") { save() }
                    .buttonStyle(.dbPrimary)
                    .accessibilityIdentifier("saveBtn")
                Button("Reset To Default") {
                    AppConfig.resetToDefaults()
                    baseUrl = AppConfig.baseURL
                    mockUrl = AppConfig.mockURL
                    app.showToast("Server URLs reset to defaults")
                }
                .buttonStyle(.dbSecondary)
                .accessibilityIdentifier("resetBtn")
                Button("Cancel") { dismiss() }
                    .buttonStyle(.dbText)
                    .accessibilityIdentifier("cancelBtn")
            }
            .padding(.top, 20)
        }
        .navigationTitle("Server URLs")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func save() {
        guard AppConfig.isValidURL(baseUrl), AppConfig.isValidURL(mockUrl) else {
            app.showToast("Please enter valid URLs (http:// or https://)")
            return
        }
        AppConfig.baseURL = baseUrl
        AppConfig.mockURL = mockUrl
        baseUrl = AppConfig.baseURL
        app.showToast("Server URLs saved")
        dismiss()
    }
}
