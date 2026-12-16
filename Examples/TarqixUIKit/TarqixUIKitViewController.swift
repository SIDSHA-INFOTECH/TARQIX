//
// TarqixUIKitViewController.swift
//
//  TARQIX — Think. Reason. Execute.
//  Author: Sidharth Shah
//  Copyright © 2026 SidSha InfoTech. All rights reserved.
//  SPDX-License-Identifier: GPL-3.0-only
//

#if canImport(UIKit)
import UIKit
import TarqixKit

/// Minimal UIKit host integration example demonstrating offline-first `TarqixAgent` execution.
@MainActor
public final class TarqixUIKitViewController: UIViewController {
    private let agent: TarqixAgent
    private let inputField = UITextField()
    private let outputView = UITextView()
    private let runButton = UIButton(type: .system)

    public init(agent: TarqixAgent = TarqixAgent(configuration: .offlineFirst)) {
        self.agent = agent
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    public override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemBackground
        title = "TARQIX UIKit"

        inputField.placeholder = "Enter command..."
        inputField.borderStyle = .roundedRect
        runButton.setTitle("Execute", for: .normal)
        runButton.addTarget(self, action: #selector(executeTapped), for: .touchUpInside)
        outputView.isEditable = false
        outputView.font = .monospacedSystemFont(ofSize: 13, weight: .regular)

        let stack = UIStackView(arrangedSubviews: [inputField, runButton, outputView])
        stack.axis = .vertical
        stack.spacing = 12
        stack.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(stack)

        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 16),
            stack.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 16),
            stack.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -16),
            stack.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -16)
        ])
    }

    @objc private func executeTapped() {
        let prompt = inputField.text ?? ""
        Task { [weak self] in
            guard let self else { return }
            do {
                let response = try await self.agent.execute(prompt)
                self.outputView.text = response.text
            } catch {
                self.outputView.text = "Error: \(error.localizedDescription)"
            }
        }
    }
}
#endif
