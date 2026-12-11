//
//  DepositWithdrawView.swift
//  Digital Bank
//
//  Deposit / Withdraw (with cheque OCR) and the entry card to Loans.
//

import SwiftUI
import UIKit

struct DepositWithdrawView: View {
    @EnvironmentObject private var app: AppState
    @ObservedObject private var money = MoneyFormat.shared

    @State private var accounts: LoadState<[UserAccount]> = .loading
    @State private var accountId: Int?
    @State private var amountText = ""
    @State private var descriptionText = ""
    @State private var isCredit = true
    @State private var showErrors = false
    @State private var busy = false
    @State private var showCamera = false
    @State private var alert: (title: String, message: String)?
    @State private var ocr = ChequeScanner()

    var body: some View {
        ScreenScroll(refresh: { await load() }) {
            StateView(state: accounts, empty: EmptySpec(title: "No accounts", text: nil, icon: DBIcon.accounts),
                      onRetry: { Task { await load() } }) { list in
                VStack(alignment: .leading, spacing: 14) {
                    form(list)
                    loansCard
                }
            }
        }
        .shellBar("Deposit / Withdraw")
        .task { await load() }
        .fullScreenCover(isPresented: $showCamera) {
            ImagePicker { image in
                showCamera = false
                if let image = image { scan(image) }
            }
            .ignoresSafeArea()
        }
        .alert(alert?.title ?? "", isPresented: Binding(get: { alert != nil }, set: { if !$0 { alert = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(alert?.message ?? "")
        }
    }

    private func form(_ list: [UserAccount]) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Deposit / Transfer").dbTitle()
            DBPicker(label: "Account",
                     options: list.compactMap { a in a.id.map { PickerOption(value: $0, title: "\(a.name ?? "") \(TransactionVisuals.shortMask(a.accountNumber))") } },
                     selection: $accountId, placeholder: "Select account",
                     error: showErrors && accountId == nil ? "Required" : nil, id: "transfer_account")
            DBTextField(label: "Amount (USD)", text: $amountText, placeholder: "0.00", prefix: "$",
                        error: showErrors ? money.validateInput(amountText, in: .usd) : nil, keyboard: .decimalPad, id: "transfer_amount")
            DBTextField(label: "Description", text: $descriptionText, placeholder: "Description", id: "transfer_description")

            DBSegmented(options: [PickerOption(value: true, title: "Credit"), PickerOption(value: false, title: "Debit")],
                        selection: $isCredit, idPrefix: "transfer_kind")

            Button {
                submit()
            } label: {
                if busy { ProgressView().tint(DB.onPrimary) } else { Text("Submit") }
            }
            .buttonStyle(.dbPrimary)
            .disabled(busy)
            .accessibilityIdentifier("transfer_submit")

            Button {
                showCamera = true
            } label: {
                Label("Deposit cheque", systemImage: "camera")
            }
            .buttonStyle(.dbSecondary)
            .accessibilityIdentifier("deposit_cheque")
        }
        .padding(16)
        .dbCard()
    }

    private var loansCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                IconBubble(systemName: DBIcon.bank, tone: .warning)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Loans").dbTitle()
                    Text("View and manage your loan options").dbCaption()
                }
            }
            Button("Open Loans") { app.open(.loanOptions) }
                .buttonStyle(.dbTonal)
                .accessibilityIdentifier("open_loans")
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .dbCard()
    }

    private func submit() {
        showErrors = true
        guard let id = accountId, money.validateInput(amountText, in: .usd) == nil, let amount = money.parseInput(amountText, in: .usd) else { return }
        hideKeyboard()
        let credit = isCredit
        let text = descriptionText.trimmingCharacters(in: .whitespaces)
        busy = true
        Task {
            defer { busy = false }
            switch await Bank.postTransaction(accountId: id, credit: credit, amount: amount, description: text) {
            case .success:
                let kind = credit ? "Deposit" : "Withdrawal"
                alert = ("\(kind) successful", "\(kind) of \(money.format(amount)) was completed successfully.")
                amountText = ""; descriptionText = ""; showErrors = false
                app.dataVersion += 1
                await load()
            case .failure(let error):
                app.report(error)
            }
        }
    }

    private func scan(_ image: UIImage) {
        ocr.scan(image) { description, amount in
            descriptionText = description
            let cleaned = amount.filter { "0123456789.,".contains($0) }
            if !cleaned.isEmpty { amountText = cleaned }
            isCredit = true
        }
    }

    private func load() async {
        await money.refresh()
        switch await Bank.userAccounts() {
        case .success(let list):
            let usable = list.filter { $0.accountType?.category?.uppercased() != "LON" }
            accounts = usable.isEmpty ? .empty : .content(usable)
            if accountId == nil || !usable.contains(where: { $0.id == accountId }) { accountId = usable.first?.id }
        case .failure(let error):
            if accounts.content == nil && !error.isSessionExpired { accounts = .error(error.message) } else { app.report(error) }
        }
    }
}

// MARK: - Cheque OCR (reuses the app's OCRProcessor)

final class ChequeScanner: NSObject, OCRProcessorDelegate {
    private let processor = OCRProcessor()
    private var completion: ((String, String) -> Void)?

    override init() {
        super.init()
        processor.delegate = self
    }

    func scan(_ image: UIImage, completion: @escaping (String, String) -> Void) {
        self.completion = completion
        DispatchQueue.global(qos: .userInitiated).async { [processor] in
            processor.process(image: image)
        }
    }

    func didExtractOCRResult(description: String, amount: String) {
        DispatchQueue.main.async { [weak self] in
            self?.completion?(description, amount)
        }
    }
}

struct ImagePicker: UIViewControllerRepresentable {
    let onImage: (UIImage?) -> Void

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = UIImagePickerController.isSourceTypeAvailable(.camera) ? .camera : .photoLibrary
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ uiViewController: UIImagePickerController, context: Context) {}

    func makeCoordinator() -> Coordinator { Coordinator(onImage) }

    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let onImage: (UIImage?) -> Void
        init(_ onImage: @escaping (UIImage?) -> Void) { self.onImage = onImage }

        func imagePickerController(_ picker: UIImagePickerController,
                                   didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            onImage(info[.originalImage] as? UIImage)
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
            onImage(nil)
        }
    }
}
