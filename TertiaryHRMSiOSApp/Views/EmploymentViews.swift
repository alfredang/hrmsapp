import SwiftUI

/// Home (staff, interns, accountants): the person's own employment details (Alfred, 26 Dec 2026).
struct MyEmploymentCard: View {
    let employment: MyEmployment

    var body: some View {
        let rows = employment.rows
        Card {
            Text("My Employment").font(.headline).foregroundStyle(Theme.ink).padding(.bottom, 4)
                .accessibilityAddTraits(.isHeader)
            ForEach(Array(rows.enumerated()), id: \.offset) { i, r in
                VStack(spacing: 0) {
                    HStack(alignment: .firstTextBaseline, spacing: 12) {
                        Text(r.label).font(.subheadline).foregroundStyle(Theme.ink.opacity(0.7))
                        Spacer()
                        Text(r.value).font(.subheadline.weight(.medium)).foregroundStyle(Theme.ink)
                            .multilineTextAlignment(.trailing)
                    }
                    .padding(.vertical, 11)
                    .accessibilityElement(children: .combine)
                    if i < rows.count - 1 { Rectangle().fill(Theme.ink.opacity(0.08)).frame(height: 1) }
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("employment.card")
    }
}

/// Job responsibilities as bullet points, read only (an admin edits them on the web).
struct JobResponsibilitiesCard: View {
    let title: String?
    let items: [String]

    var body: some View {
        Card {
            VStack(alignment: .leading, spacing: 8) {
                Text("Job Responsibilities").font(.headline).foregroundStyle(Theme.ink)
                    .accessibilityAddTraits(.isHeader)
                if let title, !title.isEmpty {
                    Text(title).font(.subheadline).foregroundStyle(Theme.ink.opacity(0.7))
                }
                if items.isEmpty {
                    Text("None listed yet.").font(.subheadline).foregroundStyle(Theme.ink.opacity(0.7))
                }
                ForEach(Array(items.enumerated()), id: \.offset) { _, item in
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text("•").accessibilityHidden(true)
                        Text(item).fixedSize(horizontal: false, vertical: true)
                    }
                    .font(.subheadline).foregroundStyle(Theme.ink)
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("employment.responsibilities")
    }
}
