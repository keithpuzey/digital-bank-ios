//
//  AtmView.swift
//  Digital Bank
//
//  ATMs tab: hosts the existing storyboard ATM locator (ATMViewController) inside SwiftUI.
//

import SwiftUI
import UIKit

struct AtmView: View {
    var body: some View {
        AtmControllerRepresentable()
            .ignoresSafeArea(.container, edges: .bottom)
            .shellBar("ATMs")
    }
}

struct AtmControllerRepresentable: UIViewControllerRepresentable {
    func makeUIViewController(context: Context) -> UIViewController {
        let storyboard = UIStoryboard(name: "Main", bundle: nil)
        return storyboard.instantiateViewController(withIdentifier: "ATMViewController")
    }

    func updateUIViewController(_ uiViewController: UIViewController, context: Context) {}
}
