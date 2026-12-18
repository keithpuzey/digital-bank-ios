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
    @State private var signInOptions: SignInOptions?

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

                    otherSignInButtons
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
        .task { signInOptions = await MobileSignIn.options() }
    }

    // MARK: Other sign-in methods (OAuth 2, SSO, web sign-in options)

    /// Shown only for the methods the server offers; an older server has none and nothing appears.
    @ViewBuilder
    private var otherSignInButtons: some View {
        if let o = signInOptions {
            if o.oauth2?.isOn == true || o.sso?.isOn == true || o.web?.isOn == true {
                Text("or").dbCaption()
            }
            if o.oauth2?.isOn == true {
                Button(o.oauth2?.label ?? "Sign in with OAuth 2") {
                    Task { await finish(MobileSignIn.signIn(kind: .oauth2, options: o)) }
                }
                .buttonStyle(.dbSecondary)
                .disabled(busy)
                .accessibilityIdentifier("oauthBtn")
            }
            if o.sso?.isOn == true {
                Button(o.sso?.label ?? "Sign in with SSO") {
                    Task { await finish(MobileSignIn.signIn(kind: .sso, options: o)) }
                }
                .buttonStyle(.dbSecondary)
                .disabled(busy)
                .accessibilityIdentifier("ssoBtn")
            }
            if o.web?.isOn == true {
                Button("More sign-in options") {
                    Task { await finish(MobileSignIn.signInWeb(options: o)) }
                }
                .font(.system(size: 14, weight: .bold))
                .foregroundColor(DB.primary)
                .disabled(busy)
                .accessibilityIdentifier("webSignInBtn")
            }
        }
    }

    /// Stores the bank token from an OAuth 2 / SSO / web sign-in and opens the app, like a normal login.
    private func finish(_ result: ApiResult<AuthResponse>) async {
        busy = true
        defer { busy = false }
        switch result {
        case .failure(let error):
            if error.message != "Sign-in was cancelled." { app.showToast(error.message) }
        case .success(let auth):
            guard SessionStore.shared.store(auth) else {
                app.showToast("Error. Login Failed")
                return
            }
            switch await Bank.currentUser() {
            case .success(let current):
                SessionStore.shared.saveUser(id: current.id, username: current.username ?? "")
                if let name = current.username { SessionStore.shared.saveUsername(name) }
                app.signedIn()
            case .failure(let error):
                if !error.isSessionExpired {
                    SessionStore.shared.clear()
                    app.showToast(error.message)
                }
            }
        }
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

    @State private var step = 1
    @State private var title: String? = nil
    @State private var firstName = ""
    @State private var lastName = ""
    @State private var gender = ""
    @State private var dob: Date = Calendar.current.date(byAdding: .year, value: -30, to: Date()) ?? Date()
    @State private var dobPicked = false
    @State private var showDobPicker = false
    @State private var ssn = ""
    @State private var email = ""
    @State private var password = ""
    @State private var confirmPassword = ""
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

    private let titles = ["Mr.", "Mrs.", "Ms."]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                if step == 1 { stepOne } else { stepTwo }
                DemoDisclaimer()
            }
            .padding(DB.screenPadding)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(DB.background.ignoresSafeArea())
        .navigationTitle("Register")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $showDobPicker) {
            NavigationStack {
                DatePicker("Date of Birth", selection: $dob, in: ...Date(), displayedComponents: .date)
                    .datePickerStyle(.graphical)
                    .padding()
                    .navigationTitle("Date of Birth")
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) {
                            Button("Done") { dobPicked = true; showDobPicker = false }
                        }
                    }
            }
            .presentationDetents([.medium, .large])
        }
        .onChange(of: ssn) { newValue in
            let formatted = Self.formatSSNInput(newValue)
            if formatted != newValue { ssn = formatted }
        }
        .alert("Error", isPresented: Binding(get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(errorMessage ?? "")
        }
    }

    // MARK: Step 1 - personal + sign-in details

    private var stepOne: some View {
        Group {
            VStack(alignment: .leading, spacing: 6) {
                Text("Tell us about yourself")
                    .font(.system(size: 28, weight: .bold))
                    .foregroundColor(DB.onSurface)
                HStack(spacing: 4) {
                    Text("Already have an account?").dbCaption()
                    Button("Sign in") { path = [] }
                        .font(.system(size: 13, weight: .bold))
                        .foregroundColor(DB.primary)
                        .accessibilityIdentifier("cancelBtn")
                }
            }
            progressBar(fraction: 0.5)

            VStack(alignment: .leading, spacing: 14) {
                sectionHeader("person.fill", "Personal details")
                DBPicker(label: "Title", options: titles.map { PickerOption(value: $0, title: $0) },
                         selection: $title, id: "titleSpinner")
                DBTextField(label: "First Name", text: $firstName, placeholder: "James",
                            capitalization: .words, autocorrect: false, id: "FnameInput")
                DBTextField(label: "Last Name", text: $lastName, placeholder: "Smith",
                            capitalization: .words, autocorrect: false, id: "LnameInput")

                VStack(alignment: .leading, spacing: 6) {
                    Text("Gender").font(.system(size: 13, weight: .bold)).foregroundColor(DB.onSurfaceVariant)
                    HStack(spacing: 10) {
                        genderButton("M", symbol: "\u{2642}")
                        genderButton("F", symbol: "\u{2640}")
                        Spacer()
                    }
                }

                VStack(alignment: .leading, spacing: 6) {
                    Text("Date of Birth").font(.system(size: 13, weight: .bold)).foregroundColor(DB.onSurfaceVariant)
                    Button {
                        dobPicked = true
                        showDobPicker = true
                    } label: {
                        HStack {
                            Text(dobPicked ? dobText() : "MM/DD/YYYY")
                                .font(.system(size: 16))
                                .foregroundColor(dobPicked ? DB.onSurface : DB.onSurfaceVariant)
                            Spacer()
                            Image(systemName: "calendar").foregroundColor(DB.onSurfaceVariant)
                        }
                        .padding(.horizontal, 14)
                        .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
                        .background(DB.surface)
                        .clipShape(RoundedRectangle(cornerRadius: DB.radiusInput, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: DB.radiusInput, style: .continuous)
                            .stroke(DB.outlineStrong, lineWidth: 1).allowsHitTesting(false))
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("dobInput")
                    Text("ex. MM/DD/YYYY").font(.system(size: 12)).foregroundColor(DB.onSurfaceVariant)
                }

                DBTextField(label: "Social Security Number", text: $ssn, placeholder: "123-45-6789",
                            helper: "Encrypted in transit and only shown masked to bank staff. ex. 123-45-6789",
                            keyboard: .numberPad, autocorrect: false, id: "ssnInput")
            }
            .dbCard(padding: 16)

            VStack(alignment: .leading, spacing: 14) {
                sectionHeader("key.fill", "Sign-in details")
                DBTextField(label: "Email Address", text: $email, placeholder: "user@gmail.com",
                            helper: "This will be your user name.", keyboard: .emailAddress,
                            capitalization: .never, autocorrect: false, id: "emailInput")
                DBTextField(label: "Password", text: $password, placeholder: "", secure: true, id: "passwordInput")
                strengthMeter
                DBTextField(label: "Confirm Password", text: $confirmPassword, placeholder: "",
                            error: (!confirmPassword.isEmpty && confirmPassword != password) ? "Passwords do not match" : nil,
                            secure: true, id: "confirmPasswordInput")
            }
            .dbCard(padding: 16)

            HStack(spacing: 10) {
                Image(systemName: "lock.fill").font(.system(size: 12)).foregroundColor(DB.onSurfaceVariant)
                Text("Your details are protected with 256-bit TLS encryption")
                    .font(.system(size: 12)).foregroundColor(DB.onSurfaceVariant)
                Spacer(minLength: 0)
            }
            Button {
                goNext()
            } label: {
                HStack(spacing: 8) { Text("Next"); Image(systemName: "arrow.right") }
            }
            .buttonStyle(.dbPrimary)
            .accessibilityIdentifier("nextBtn")
        }
    }

    // MARK: Step 2 - address, phones, terms

    private var stepTwo: some View {
        Group {
            VStack(alignment: .leading, spacing: 6) {
                Text("STEP 2 OF 2")
                    .font(.system(size: 12, weight: .bold)).tracking(1).foregroundColor(DB.primary)
                Text("How can we reach you?")
                    .font(.system(size: 28, weight: .bold)).foregroundColor(DB.onSurface)
                Text("Almost done, \(firstName.trimmingCharacters(in: .whitespaces)). Add your address and phone numbers to finish opening your account.")
                    .dbCaption()
            }
            progressBar(fraction: 1.0)

            VStack(alignment: .leading, spacing: 14) {
                sectionHeader("house.fill", "Home address")
                DBTextField(label: "Address", text: $address, placeholder: "123 Digital Lane",
                            capitalization: .words, autocorrect: false, id: "addressInput")
                DBTextField(label: "Locality", text: $locality, placeholder: "Internet City",
                            capitalization: .words, autocorrect: false, id: "localityInput")
                HStack(alignment: .top, spacing: 10) {
                    DBTextField(label: "Region", text: $region, placeholder: "CA",
                                capitalization: .characters, autocorrect: false, id: "regionInput")
                    DBTextField(label: "Postal Code", text: $postalCode, placeholder: "94302",
                                capitalization: .characters, autocorrect: false, id: "zipCodeInput")
                }
                DBTextField(label: "Country", text: $country, placeholder: "US",
                            capitalization: .characters, autocorrect: false, id: "countryInput")
            }
            .dbCard(padding: 16)

            VStack(alignment: .leading, spacing: 14) {
                sectionHeader("phone.fill", "Phone numbers")
                DBTextField(label: "Home Phone", text: $homePhone, placeholder: "(547) 392-5436",
                            keyboard: .phonePad, autocorrect: false, id: "homephoneInput")
                DBTextField(label: "Mobile Phone (optional)", text: $mobilePhone, placeholder: "(547) 392-5436",
                            keyboard: .phonePad, autocorrect: false, id: "mobilephoneInput")
                DBTextField(label: "Work Phone (optional)", text: $workPhone, placeholder: "(547) 392-5436",
                            helper: "ex. (547) 392-5436", keyboard: .phonePad, autocorrect: false, id: "workphoneInput")
            }
            .dbCard(padding: 16)

            Button {
                agreed.toggle()
            } label: {
                HStack(alignment: .top, spacing: 12) {
                    Image(systemName: agreed ? "checkmark.square.fill" : "square")
                        .font(.system(size: 22))
                        .foregroundColor(agreed ? DB.primary : DB.outlineStrong)
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Agree the terms and policy")
                            .font(.system(size: 14, weight: .bold)).foregroundColor(DB.onSurfaceVariant)
                        Text("I confirm the details above are correct and agree to the Digital Bank account terms and privacy policy.")
                            .font(.system(size: 13)).foregroundColor(DB.onSurfaceVariant)
                            .multilineTextAlignment(.leading)
                    }
                    Spacer(minLength: 0)
                }
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
                .dbCard()
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("agreeCheckBox")
            .accessibilityAddTraits(agreed ? .isSelected : [])

            HStack {
                Button {
                    step = 1
                } label: {
                    HStack(spacing: 6) { Image(systemName: "arrow.left"); Text("Start over") }
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(DB.onSurfaceVariant)
                }
                .accessibilityIdentifier("backBtn")
                Spacer()
                Button {
                    Task { await register() }
                } label: {
                    if busy { ProgressView().tint(DB.onPrimary) }
                    else { HStack(spacing: 8) { Text("Register"); Image(systemName: "checkmark") } }
                }
                .buttonStyle(.dbPrimary)
                .frame(maxWidth: 170)
                .disabled(busy)
                .accessibilityIdentifier("regBtn")
            }
        }
    }

    // MARK: Pieces

    private func sectionHeader(_ symbol: String, _ text: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: symbol).font(.system(size: 14)).foregroundColor(DB.primary)
            Text(text).font(.system(size: 17, weight: .bold)).foregroundColor(DB.onSurface)
        }
    }

    private func progressBar(fraction: CGFloat) -> some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(DB.surfaceVariant)
                Capsule()
                    .fill(LinearGradient(colors: [DB.primary, DB.secondary], startPoint: .leading, endPoint: .trailing))
                    .frame(width: geo.size.width * fraction)
            }
        }
        .frame(height: 8)
        .accessibilityHidden(true)
    }

    private func genderButton(_ value: String, symbol: String) -> some View {
        Button {
            gender = value
        } label: {
            HStack(spacing: 6) {
                Text(symbol)
                Text(value).font(.system(size: 15, weight: .bold))
            }
            .foregroundColor(gender == value ? DB.onPrimaryContainer : DB.onSurface)
            .padding(.horizontal, 20)
            .frame(minHeight: 48)
            .background(gender == value ? DB.primaryContainer : DB.surface)
            .clipShape(RoundedRectangle(cornerRadius: DB.radiusInput, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: DB.radiusInput, style: .continuous)
                .stroke(gender == value ? DB.primary : DB.outlineStrong, lineWidth: 1))
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("gender_\(value.lowercased())")
        .accessibilityAddTraits(gender == value ? .isSelected : [])
    }

    private var passwordRules: [(String, Bool)] {
        [("8+ characters", password.count >= 8),
         ("Uppercase", password.contains { $0.isUppercase }),
         ("Lowercase", password.contains { $0.isLowercase }),
         ("Number", password.contains { $0.isNumber })]
    }

    private var strengthMeter: some View {
        let rules = passwordRules
        let met = rules.filter { $0.1 }.count
        return VStack(alignment: .leading, spacing: 8) {
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(DB.surfaceVariant)
                    Capsule().fill(met == 4 ? DB.amountPositive : DB.primary)
                        .frame(width: geo.size.width * CGFloat(met) / 4)
                }
            }
            .frame(height: 6)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 110), alignment: .leading)], alignment: .leading, spacing: 6) {
                ForEach(rules, id: \.0) { rule in
                    HStack(spacing: 6) {
                        Image(systemName: rule.1 ? "checkmark.circle.fill" : "circle")
                            .font(.system(size: 12))
                            .foregroundColor(rule.1 ? DB.amountPositive : DB.onSurfaceVariant)
                        Text(rule.0).font(.system(size: 12)).foregroundColor(DB.onSurfaceVariant)
                    }
                }
            }
        }
        .accessibilityElement(children: .combine)
    }

    // MARK: Logic

    /// Progressive SSN mask: 123 -> 123-4 -> 123-45-6789 (digits only, max 9).
    static func formatSSNInput(_ text: String) -> String {
        let digits = String(text.filter { $0.isNumber }.prefix(9))
        var out = ""
        for (index, ch) in digits.enumerated() {
            if index == 3 || index == 5 { out.append("-") }
            out.append(ch)
        }
        return out
    }

    private func formatSSN(_ text: String) -> String { Self.formatSSNInput(text) }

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

    private func goNext() {
        let trimmedEmail = email.trimmingCharacters(in: .whitespaces)
        let ssnDigits = ssn.filter { $0.isNumber }.count
        let checks: [(Bool, String)] = [
            (title == nil, "Please select your title."),
            (firstName.trimmingCharacters(in: .whitespaces).isEmpty, "Your First name is required."),
            (lastName.trimmingCharacters(in: .whitespaces).isEmpty, "Your Last name is required."),
            (gender.isEmpty, "Please select your gender."),
            (dobText().isEmpty, "Your Date Of Birth is Required"),
            (ssnDigits != 9, "Enter a valid 9-digit Social Security Number."),
            (trimmedEmail.isEmpty, "Your email is required."),
            (!trimmedEmail.isEmpty && !isValidEmail(trimmedEmail), "Invalid email"),
            (password.isEmpty, "Password required"),
            (!password.isEmpty && !passwordRules.allSatisfy { $0.1 },
             "Password needs 8+ characters, an uppercase letter, a lowercase letter and a number."),
            (confirmPassword != password, "Passwords do not match")
        ]
        if let failed = checks.first(where: { $0.0 }) {
            app.showToast(failed.1)
            return
        }
        step = 2
    }

    private func register() async {
        let trimmedEmail = email.trimmingCharacters(in: .whitespaces)
        let checks: [(Bool, String)] = [
            (address.trimmingCharacters(in: .whitespaces).isEmpty, "Your Address is Required"),
            (locality.trimmingCharacters(in: .whitespaces).isEmpty, "Your Locality is Required"),
            (region.trimmingCharacters(in: .whitespaces).isEmpty, "Your Region is Required"),
            (postalCode.trimmingCharacters(in: .whitespaces).isEmpty, "Your Post Code is Required"),
            (country.trimmingCharacters(in: .whitespaces).isEmpty, "Your Country is Required"),
            (homePhone.trimmingCharacters(in: .whitespaces).isEmpty, "Your Home Phone is Required"),
            (!agreed, "Please agree to the Terms and Conditions.")
        ]
        if let failed = checks.first(where: { $0.0 }) {
            app.showToast(failed.1)
            return
        }

        let request = RegistrationRequest(
            title: title ?? "Mr.", firstName: firstName, lastName: lastName, gender: gender, dob: dobText(),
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
