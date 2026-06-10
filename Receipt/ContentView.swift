//
//  ContentView.swift
//  Receipt
//
//  Created by Anand Munkherdene on 2026/06/09.
//

import SwiftUI
import PhotosUI
import UIKit
import Vision
import ImageIO

struct ContentView: View {
    @State private var receipts: [Receipt] = []
    @State private var searchText = ""
    @State private var selectedPhotoItems: [PhotosPickerItem] = []
    @State private var attachedPhotos: [ReceiptPhoto] = []
    @State private var photoToPreview: ReceiptPhoto?
    @State private var photoImportError: String?
    @State private var processingPhotoCount = 0

    private var filteredReceipts: [Receipt] {
        guard !searchText.isEmpty else { return receipts }

        return receipts.compactMap { receipt in
            let storeMatches = receipt.storeName.localizedCaseInsensitiveContains(searchText)
            let matchingItems = receipt.items.filter {
                $0.name.localizedCaseInsensitiveContains(searchText)
            }

            if storeMatches {
                return receipt
            }

            if !matchingItems.isEmpty {
                return receipt.withItems(matchingItems)
            }

            return nil
        }
    }

    private var allItems: [ReceiptItem] {
        filteredReceipts.flatMap(\.items)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(spacing: 20) {
                    summaryCard
                    photoAttachments

                    if filteredReceipts.isEmpty {
                        if searchText.isEmpty {
                            ContentUnavailableView(
                                "No Receipts Yet",
                                systemImage: "doc.text.magnifyingglass",
                                description: Text("Attach a receipt photo to get started.")
                            )
                            .padding(.top, 48)
                        } else {
                            ContentUnavailableView.search(text: searchText)
                            .padding(.top, 48)
                        }
                    } else {
                        ForEach(filteredReceipts) { receipt in
                            receiptSection(receipt)
                        }
                    }
                }
                .padding()
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("Receipts")
            .searchable(text: $searchText, prompt: "Search stores or items")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    PhotosPicker(
                        selection: $selectedPhotoItems,
                        maxSelectionCount: 10,
                        matching: .images
                    ) {
                        Label("Attach receipts", systemImage: "photo.badge.plus")
                    }
                }
            }
            .onChange(of: selectedPhotoItems) { _, newItems in
                Task {
                    await loadPhotos(from: newItems)
                }
            }
            .sheet(item: $photoToPreview) { photo in
                ReceiptPhotoPreview(photo: photo)
            }
            .alert(
                "Couldn’t Attach Photo",
                isPresented: Binding(
                    get: { photoImportError != nil },
                    set: { if !$0 { photoImportError = nil } }
                )
            ) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(photoImportError ?? "")
            }
        }
    }

    private var photoAttachments: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label("Receipt Photos", systemImage: "photo.on.rectangle.angled")
                    .font(.headline)

                Spacer()

                if !attachedPhotos.isEmpty {
                    if processingPhotoCount > 0 {
                        ProgressView()
                            .controlSize(.small)
                        Text("Reading \(processingPhotoCount)")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    } else {
                        Text("\(attachedPhotos.count)")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                }
            }

            if attachedPhotos.isEmpty {
                PhotosPicker(
                    selection: $selectedPhotoItems,
                    maxSelectionCount: 10,
                    matching: .images
                ) {
                    Label("Choose from Photos", systemImage: "photo.badge.plus")
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 22)
                        .foregroundStyle(.indigo)
                        .background(
                            Color.indigo.opacity(0.08),
                            in: RoundedRectangle(cornerRadius: 14)
                        )
                }
                .buttonStyle(.plain)
            } else {
                ScrollView(.horizontal) {
                    LazyHStack(spacing: 12) {
                        ForEach(attachedPhotos) { photo in
                            Button {
                                photoToPreview = photo
                            } label: {
                                Image(uiImage: photo.image)
                                    .resizable()
                                    .scaledToFill()
                                    .frame(width: 110, height: 140)
                                    .clipShape(RoundedRectangle(cornerRadius: 12))
                                    .overlay(alignment: .topTrailing) {
                                        Button {
                                            removePhoto(photo)
                                        } label: {
                                            Image(systemName: "xmark.circle.fill")
                                                .font(.title3)
                                                .symbolRenderingMode(.palette)
                                                .foregroundStyle(.white, .black.opacity(0.65))
                                                .padding(6)
                                        }
                                        .buttonStyle(.plain)
                                    }
                            }
                            .buttonStyle(.plain)
                        }

                        PhotosPicker(
                            selection: $selectedPhotoItems,
                            maxSelectionCount: 10,
                            matching: .images
                        ) {
                            VStack(spacing: 8) {
                                Image(systemName: "plus")
                                    .font(.title2)
                                Text("Add")
                                    .font(.caption)
                            }
                            .frame(width: 80, height: 140)
                            .foregroundStyle(.indigo)
                            .background(
                                Color.indigo.opacity(0.08),
                                in: RoundedRectangle(cornerRadius: 12)
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }
                .scrollIndicators(.hidden)
            }
        }
        .padding()
        .background(.background, in: RoundedRectangle(cornerRadius: 20))
    }

    private var summaryCard: some View {
        HStack(spacing: 0) {
            summaryValue(
                title: "Receipts",
                value: "\(filteredReceipts.count)",
                systemImage: "doc.text"
            )

            Divider()
                .frame(height: 44)

            summaryValue(
                title: "Items",
                value: "\(allItems.filter { !$0.isDiscount }.count)",
                systemImage: "cart"
            )

            Divider()
                .frame(height: 44)

            summaryValue(
                title: "Total",
                value: filteredReceipts.reduce(0) { $0 + $1.total }.yen,
                systemImage: "yensign.circle"
            )
        }
        .padding(.vertical, 18)
        .background(.background, in: RoundedRectangle(cornerRadius: 20))
    }

    private func summaryValue(title: String, value: String, systemImage: String) -> some View {
        VStack(spacing: 6) {
            Label(title, systemImage: systemImage)
                .font(.caption)
                .foregroundStyle(.secondary)
                .labelStyle(.titleAndIcon)

            Text(value)
                .font(.headline)
                .monospacedDigit()
        }
        .frame(maxWidth: .infinity)
    }

    private func receiptSection(_ receipt: Receipt) -> some View {
        VStack(spacing: 0) {
            NavigationLink {
                ReceiptDetailView(receipt: receipt)
            } label: {
                HStack(spacing: 12) {
                    Image(systemName: "building.2.crop.circle.fill")
                        .font(.title2)
                        .foregroundStyle(.white, Color.indigo)

                    VStack(alignment: .leading, spacing: 3) {
                        Text(receipt.storeName)
                            .font(.headline)
                            .foregroundStyle(.primary)

                        Text(receipt.date.formatted(date: .abbreviated, time: .shortened))
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }

                    Spacer()

                    Text(receipt.total.yen)
                        .font(.title3.bold())
                        .foregroundStyle(.primary)
                        .monospacedDigit()

                    Image(systemName: "chevron.right")
                        .font(.caption.bold())
                        .foregroundStyle(.tertiary)
                }
                .padding()
            }
            .buttonStyle(.plain)

            Divider()
                .padding(.leading, 16)

            if receipt.items.isEmpty {
                Label(
                    "No reliable item rows detected. Try a clearer, upright photo.",
                    systemImage: "exclamationmark.magnifyingglass"
                )
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .padding()
            } else {
                ForEach(receipt.items) { item in
                    itemRow(item)

                    if item.id != receipt.items.last?.id {
                        Divider()
                            .padding(.leading, 52)
                    }
                }
            }
        }
        .background(.background, in: RoundedRectangle(cornerRadius: 20))
        .clipShape(RoundedRectangle(cornerRadius: 20))
    }

    private func itemRow(_ item: ReceiptItem) -> some View {
        HStack(spacing: 12) {
            Image(systemName: item.isDiscount ? "tag.fill" : "basket.fill")
                .frame(width: 24, height: 24)
                .foregroundStyle(item.isDiscount ? .orange : .indigo)

            VStack(alignment: .leading, spacing: 3) {
                Text(item.name)
                    .font(.body)

                Text(item.isDiscount ? "Discount" : "Purchased item")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Spacer()

            Text(item.price.yen)
                .font(.body.weight(.semibold))
                .foregroundStyle(item.isDiscount ? .orange : .primary)
                .monospacedDigit()
        }
        .padding(.horizontal)
        .padding(.vertical, 12)
    }

    @MainActor
    private func loadPhotos(from items: [PhotosPickerItem]) async {
        guard !items.isEmpty else { return }

        for item in items {
            do {
                guard let data = try await item.loadTransferable(type: Data.self),
                      let image = UIImage(data: data) else {
                    continue
                }

                let photo = ReceiptPhoto(image: image)
                attachedPhotos.append(photo)
                processingPhotoCount += 1

                do {
                    let receipt = try await ReceiptScanner.scan(data: data, sourcePhotoID: photo.id)
                    receipts.insert(receipt, at: 0)
                } catch {
                    photoImportError = error.localizedDescription
                }

                processingPhotoCount -= 1
            } catch {
                photoImportError = error.localizedDescription
            }
        }

        selectedPhotoItems = []
    }

    private func removePhoto(_ photo: ReceiptPhoto) {
        attachedPhotos.removeAll { $0.id == photo.id }
        receipts.removeAll { $0.sourcePhotoID == photo.id }
    }
}

private struct ReceiptPhotoPreview: View {
    let photo: ReceiptPhoto
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView([.horizontal, .vertical]) {
                Image(uiImage: photo.image)
                    .resizable()
                    .scaledToFit()
                    .frame(maxWidth: .infinity)
            }
            .background(.black)
            .navigationTitle("Receipt Photo")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") {
                        dismiss()
                    }
                }
            }
        }
    }
}

private struct ReceiptPhoto: Identifiable {
    let id = UUID()
    let image: UIImage
}

private struct ReceiptDetailView: View {
    let receipt: Receipt

    var body: some View {
        List {
            Section("Purchase") {
                LabeledContent("Store", value: receipt.storeName)
                LabeledContent(
                    "Date",
                    value: receipt.date.formatted(date: .long, time: .shortened)
                )
            }

            Section("Items") {
                if receipt.items.isEmpty {
                    ContentUnavailableView(
                        "No Reliable Items",
                        systemImage: "exclamationmark.magnifyingglass",
                        description: Text("Try scanning a clearer, upright receipt photo.")
                    )
                } else {
                    ForEach(receipt.items) { item in
                        HStack {
                            Text(item.name)
                            Spacer()
                            Text(item.price.yen)
                                .foregroundStyle(item.isDiscount ? .orange : .primary)
                                .monospacedDigit()
                        }
                    }
                }
            }

            Section("Summary") {
                LabeledContent("Subtotal", value: receipt.subtotal.yen)
                LabeledContent("Tax", value: receipt.tax.yen)

                LabeledContent {
                    Text(receipt.total.yen)
                        .fontWeight(.bold)
                        .monospacedDigit()
                } label: {
                    Text("Total")
                        .fontWeight(.bold)
                }
            }
        }
        .navigationTitle(receipt.storeName)
        .navigationBarTitleDisplayMode(.inline)
    }
}

private struct Receipt: Identifiable {
    let id: UUID
    let sourcePhotoID: UUID?
    let storeName: String
    let date: Date
    let items: [ReceiptItem]
    let subtotal: Int
    let tax: Int
    let total: Int

    func withItems(_ items: [ReceiptItem]) -> Receipt {
        Receipt(
            id: id,
            sourcePhotoID: sourcePhotoID,
            storeName: storeName,
            date: date,
            items: items,
            subtotal: subtotal,
            tax: tax,
            total: total
        )
    }
}

private enum ReceiptScanner {
    private static let receiptWords: [String] = [
        "合計",
        "小計",
        "税",
        "total",
        "subtotal",
        "レシート",
        "領収",
        "割引",
        "お預",
        "釣",
        "商品"
    ]
    private static let customWords: [String] = [
        "合計",
        "小計",
        "外税",
        "内税",
        "消費税",
        "割引",
        "お預り",
        "お釣り",
        "商品",
        "イオン",
        "レジ"
    ]

    static func scan(data: Data, sourcePhotoID: UUID) async throws -> Receipt {
        let orientations: [CGImagePropertyOrientation] = [.up, .right, .down, .left]
        var bestReceipt: Receipt?
        var bestScore = Int.min

        for orientation in orientations {
            var request = RecognizeTextRequest()
            request.recognitionLevel = .accurate
            request.usesLanguageCorrection = true
            request.automaticallyDetectsLanguage = false
            request.recognitionLanguages = [
                Locale.Language(identifier: "ja"),
                Locale.Language(identifier: "en")
            ]
            request.customWords = customWords

            let observations = try await request.perform(on: data, orientation: orientation)
            let lines = groupIntoRows(makeFragments(from: observations))
            guard !lines.isEmpty else { continue }

            let receipt = ReceiptParser.parse(lines: lines, sourcePhotoID: sourcePhotoID)
            let score = receiptScore(for: lines, receipt: receipt)

            if score > bestScore {
                bestScore = score
                bestReceipt = receipt
            }
        }

        guard let bestReceipt else {
            throw ReceiptScanError.noText
        }

        return bestReceipt
    }

    private static func makeFragments(
        from observations: [RecognizedTextObservation]
    ) -> [OCRFragment] {
        let fragments = observations.compactMap { observation -> OCRFragment? in
            guard let text = observation.topCandidates(1).first?.string
                .trimmingCharacters(in: .whitespacesAndNewlines),
                  !text.isEmpty else {
                return nil
            }

            return OCRFragment(text: text, boundingBox: observation.boundingBox.cgRect)
        }
        return fragments
    }

    private static func groupIntoRows(_ fragments: [OCRFragment]) -> [OCRLine] {
        let sorted = fragments.sorted {
            if abs($0.boundingBox.midY - $1.boundingBox.midY) > 0.01 {
                return $0.boundingBox.midY > $1.boundingBox.midY
            }
            return $0.boundingBox.minX < $1.boundingBox.minX
        }
        var rows: [[OCRFragment]] = []

        for fragment in sorted {
            if let index = rows.firstIndex(where: { row in
                guard let first = row.first else { return false }
                let tolerance = max(first.boundingBox.height, fragment.boundingBox.height) * 0.65
                return abs(first.boundingBox.midY - fragment.boundingBox.midY) <= tolerance
            }) {
                rows[index].append(fragment)
            } else {
                rows.append([fragment])
            }
        }

        return rows.map { row in
            let ordered = row.sorted { $0.boundingBox.minX < $1.boundingBox.minX }
            let text = ordered.map(\.text).joined(separator: " ")
            let box = ordered.dropFirst().reduce(ordered[0].boundingBox) {
                $0.union($1.boundingBox)
            }
            return OCRLine(text: text, boundingBox: box)
        }
        .sorted { $0.boundingBox.midY > $1.boundingBox.midY }
    }

    private static func receiptScore(for lines: [OCRLine], receipt: Receipt) -> Int {
        let amountPattern = #"[¥￥]?\s*[+\-−]?\s*\d[\d,]*\s*(?:円)?\s*[※＊*]?\s*$"#
        var score = min(lines.count, 40)

        for line in lines {
            let text = line.text.lowercased()
            let compactText = text.filter { !$0.isWhitespace }

            if text.range(of: amountPattern, options: .regularExpression) != nil {
                score += text.rangeOfCharacter(from: .letters) == nil ? 2 : 8
            }
            if receiptWords.contains(where: { compactText.contains($0) }) {
                score += 12
            }
            score += japaneseCharacterCount(in: text) * 3
            if text.range(
                of: #"\d{4}[/.\-年]\d{1,2}[/.\-月]\d{1,2}"#,
                options: .regularExpression
            ) != nil {
                score += 15
            }
        }

        let realItems = receipt.items.filter { $0.name != "Review attached receipt" }
        score += realItems.count * 30

        if receipt.storeName != "Scanned Receipt" {
            score += 20
        }

        if receipt.subtotal > 0, receipt.total >= receipt.subtotal {
            score += 25
        }

        let itemSum = realItems.reduce(0) { $0 + $1.price }
        if receipt.subtotal > 0, abs(itemSum - receipt.subtotal) <= 2 {
            score += 60
        }

        return score
    }

    private static func japaneseCharacterCount(in value: String) -> Int {
        value.unicodeScalars.filter {
            let scalar = Int($0.value)
            return (0x3040...0x30FF).contains(scalar)
                || (0x4E00...0x9FFF).contains(scalar)
        }
        .count
    }
}

private enum ReceiptParser {
    private static let summaryWords = [
        "total", "subtotal", "tax", "合計", "小計", "消費税", "外税", "内税",
        "お預り", "お預かり", "釣銭", "お釣り", "change", "cash"
    ]
    private static let metadataWords = [
        "tel", "fax", "レジ", "登録番号", "取引", "伝票", "担当", "visa", "master",
        "カード", "承認", "aid", "会員", "ポイント", "barcode", "領収", "receipt",
        "お買上", "商品数", "決済", "端末", "番号", "クレジット"
    ]
    private static let dateFormats: [String] = [
        "yyyy/MM/dd HH:mm",
        "yyyy-MM-dd HH:mm",
        "yyyy.MM.dd HH:mm",
        "yyyy年M月d日 HH:mm",
        "yyyy M/d HH:mm",
        "yyyy/MM/dd",
        "yyyy-MM-dd",
        "yyyy.MM.dd",
        "yyyy年M月d日",
        "MM/dd/yyyy",
        "MM-dd-yyyy"
    ]

    static func parse(lines: [OCRLine], sourcePhotoID: UUID) -> Receipt {
        let texts = lines.map(\.text)
        let datedLine = texts.first { parseDate(from: $0) != nil }
        let date = datedLine.flatMap { parseDate(from: $0) } ?? Date()
        let storeName = detectStoreName(in: texts)
        let total = detectSummaryAmount(in: texts, labels: ["合計", "total"])
        let subtotal = detectSummaryAmount(in: texts, labels: ["小計", "subtotal"])
        let tax = detectTaxAmount(in: texts)
        let items = detectItems(in: lines)
        let calculatedSubtotal = items.reduce(0) { $0 + $1.price }
        let resolvedSubtotal = subtotal ?? calculatedSubtotal
        let resolvedTax: Int
        if let total, let subtotal {
            resolvedTax = max(0, total - subtotal)
        } else {
            resolvedTax = tax ?? max(0, (total ?? resolvedSubtotal) - resolvedSubtotal)
        }
        let resolvedTotal = total ?? resolvedSubtotal + resolvedTax

        return Receipt(
            id: UUID(),
            sourcePhotoID: sourcePhotoID,
            storeName: storeName,
            date: date,
            items: items.isEmpty
                ? [ReceiptItem(name: "Review attached receipt", price: resolvedTotal)]
                : items,
            subtotal: resolvedSubtotal,
            tax: resolvedTax,
            total: resolvedTotal
        )
    }

    private static func detectItems(in lines: [OCRLine]) -> [ReceiptItem] {
        var items: [ReceiptItem] = []
        var previousLine: String?

        for line in lines {
            let text = line.text
            let normalized = text.lowercased()

            if isSubtotalOrLater(normalized) {
                break
            }

            if containsSummaryWord(normalized)
                || containsMetadataWord(normalized)
                || parseDate(from: text) != nil {
                previousLine = text
                continue
            }

            guard let amount = amountAtEnd(of: text),
                  (1...9_999_999).contains(abs(amount)) else {
                previousLine = text
                continue
            }

            let inlineName = removingTrailingAmount(from: text)
            let name = inlineName.isEmpty ? (previousLine ?? "") : inlineName

            guard !name.isEmpty,
                  amount != 0,
                  !containsSummaryWord(name.lowercased()),
                  !containsMetadataWord(name.lowercased()),
                  name.rangeOfCharacter(from: .letters) != nil,
                  digitRatio(in: name) < 0.5 else {
                previousLine = text
                continue
            }

            let isDiscount = amount < 0
                || name.contains("割引")
                || name.lowercased().contains("discount")
            items.append(ReceiptItem(name: name, price: amount, isDiscount: isDiscount))
            previousLine = text
        }

        return items
    }

    private static func isSubtotalOrLater(_ value: String) -> Bool {
        let normalized = normalizedForMatching(value)
        return normalized.contains("小計")
            || normalized.contains("subtotal")
    }

    private static func detectStoreName(in lines: [String]) -> String {
        for line in lines.prefix(8) {
            let lowered = line.lowercased()
            let isUseful = line.rangeOfCharacter(from: .letters) != nil
                && amountAtEnd(of: line) == nil
                && parseDate(from: line) == nil
                && !containsSummaryWord(lowered)
                && !lowered.contains("receipt")
                && !lowered.contains("領収")

            if isUseful {
                return line
            }
        }

        return "Scanned Receipt"
    }

    private static func detectSummaryAmount(in lines: [String], labels: [String]) -> Int? {
        for line in lines.reversed() {
            let lowered = normalizedForMatching(line)
            if labels.contains(where: { lowered.contains(normalizedForMatching($0)) }),
               let amount = amountAtEnd(of: line) {
                return amount
            }
        }

        return nil
    }

    private static func detectTaxAmount(in lines: [String]) -> Int? {
        let taxLines = lines.compactMap { line -> Int? in
            let normalized = normalizedForMatching(line)
            let containsTaxLabel = ["消費税", "外税", "内税", "tax"].contains {
                normalized.contains(normalizedForMatching($0))
            }
            let isTaxableBase = normalized.contains("対象")
                || normalized.contains("課税")
                || normalized.contains("taxable")

            guard containsTaxLabel, !isTaxableBase else { return nil }
            return amountAtEnd(of: line)
        }

        guard !taxLines.isEmpty else { return nil }
        return taxLines.reduce(0, +)
    }

    private static func containsSummaryWord(_ value: String) -> Bool {
        let normalized = normalizedForMatching(value)
        return summaryWords.contains {
            normalized.contains(normalizedForMatching($0))
        }
    }

    private static func containsMetadataWord(_ value: String) -> Bool {
        let normalized = normalizedForMatching(value)
        return metadataWords.contains {
            normalized.contains(normalizedForMatching($0))
        }
    }

    private static func normalizedForMatching(_ value: String) -> String {
        value.lowercased().filter { !$0.isWhitespace }
    }

    private static func containsProductCharacters(_ value: String) -> Bool {
        value.unicodeScalars.contains {
            CharacterSet.letters.contains($0)
                || (0x3040...0x30FF).contains(Int($0.value))
                || (0x4E00...0x9FFF).contains(Int($0.value))
        }
    }

    private static func digitRatio(in value: String) -> Double {
        let characters = value.filter { !$0.isWhitespace }
        guard !characters.isEmpty else { return 1 }
        return Double(characters.filter(\.isNumber).count) / Double(characters.count)
    }

    private static func amountAtEnd(of line: String) -> Int? {
        let pattern = #"(?:^|\s)([+\-−]?\s*[¥￥$€£]?\s*\d{1,7}(?:,\d{3})*)\s*(?:円)?\s*[※＊*]?\s*$"#
        guard let range = line.range(of: pattern, options: .regularExpression) else {
            return nil
        }

        let value = String(line[range])
            .replacingOccurrences(of: "−", with: "-")
            .filter { $0.isNumber || $0 == "-" }

        guard let amount = Int(value), abs(amount) <= 9_999_999 else {
            return nil
        }

        return amount
    }

    private static func removingTrailingAmount(from line: String) -> String {
        let pattern = #"\s+[+\-−]?\s*[¥￥$€£]?\s*\d{1,7}(?:,\d{3})*\s*(?:円)?\s*[※＊*]?\s*$"#
        return line.replacingOccurrences(
            of: pattern,
            with: "",
            options: .regularExpression
        )
        .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func parseDate(from line: String) -> Date? {
        for format in dateFormats {
            let formatter = DateFormatter()
            formatter.locale = Locale(identifier: "en_US_POSIX")
            formatter.dateFormat = format
            formatter.isLenient = true

            if let range = line.range(
                of: datePattern(for: format),
                options: .regularExpression
            ) {
                let matchedDate = String(line[range])
                    .replacingOccurrences(of: #"年\s+"#, with: "年", options: .regularExpression)
                    .replacingOccurrences(of: #"月\s+"#, with: "月", options: .regularExpression)
                    .replacingOccurrences(of: #"\([^)]+\)"#, with: "", options: .regularExpression)

                if let date = formatter.date(from: matchedDate) {
                    return date
                }
            }
        }

        return nil
    }

    private static func datePattern(for format: String) -> String {
        switch format {
        case "yyyy/MM/dd HH:mm": return #"\d{4}/\d{1,2}/\d{1,2}\s+\d{1,2}:\d{2}"#
        case "yyyy-MM-dd HH:mm": return #"\d{4}-\d{1,2}-\d{1,2}\s+\d{1,2}:\d{2}"#
        case "yyyy.MM.dd HH:mm": return #"\d{4}\.\d{1,2}\.\d{1,2}\s+\d{1,2}:\d{2}"#
        case "yyyy年M月d日 HH:mm": return #"\d{4}年\s*\d{1,2}月\s*\d{1,2}日\s+\d{1,2}:\d{2}"#
        case "yyyy M/d HH:mm": return #"\d{4}\s+\d{1,2}/\d{1,2}(?:\([^)]+\))?\s+\d{1,2}:\d{2}"#
        case "yyyy/MM/dd": return #"\d{4}/\d{1,2}/\d{1,2}"#
        case "yyyy-MM-dd": return #"\d{4}-\d{1,2}-\d{1,2}"#
        case "yyyy.MM.dd": return #"\d{4}\.\d{1,2}\.\d{1,2}"#
        case "yyyy年M月d日": return #"\d{4}年\s*\d{1,2}月\s*\d{1,2}日"#
        case "MM/dd/yyyy": return #"\d{1,2}/\d{1,2}/\d{4}"#
        default: return #"\d{1,2}-\d{1,2}-\d{4}"#
        }
    }
}

private struct OCRFragment {
    let text: String
    let boundingBox: CGRect
}

private struct OCRLine {
    let text: String
    let boundingBox: CGRect
}

private enum ReceiptScanError: LocalizedError {
    case noText

    var errorDescription: String? {
        "No readable text was found. Try a clearer, upright receipt photo."
    }
}

private struct ReceiptItem: Identifiable {
    let id = UUID()
    let name: String
    let price: Int
    var isDiscount = false
}

private extension Int {
    var yen: String {
        let formatter = NumberFormatter()
        formatter.numberStyle = .currency
        formatter.currencyCode = "JPY"
        formatter.maximumFractionDigits = 0
        return formatter.string(from: NSNumber(value: self)) ?? "¥\(self)"
    }
}

#Preview {
    ContentView()
}

