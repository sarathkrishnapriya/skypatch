import SwiftUI

/// Simple 7-widget SwiftUI SDUI renderer matching `spec/sdui.schema.json`.
public struct SkyPatchSduiNode: Codable, Identifiable, Sendable {
    public var id: String { nodeId ?? "\(type)-\(text ?? "")" }
    public let nodeId: String?
    public let type: String
    public let text: String?
    public let subtitle: String?
    public let imageUrl: String?
    public let tone: String?
    public let visibleIfFlag: String?
    public let children: [SkyPatchSduiNode]?

    enum CodingKeys: String, CodingKey {
        case nodeId = "id"
        case type, text, subtitle, tone, children
        case imageUrl = "image_url"
        case visibleIfFlag = "visible_if_flag"
    }
}

public struct SkyPatchSduiView: View {
    public let root: SkyPatchSduiNode
    public let featureFlags: [String: Bool]
    public let onButtonTap: ((SkyPatchSduiNode) -> Void)?

    public init(
        root: SkyPatchSduiNode,
        featureFlags: [String: Bool] = [:],
        onButtonTap: ((SkyPatchSduiNode) -> Void)? = nil
    ) {
        self.root = root
        self.featureFlags = featureFlags
        self.onButtonTap = onButtonTap
    }

    public var body: some View {
        render(node: root)
    }

    @ViewBuilder
    private func render(node: SkyPatchSduiNode) -> some View {
        if let flag = node.visibleIfFlag, featureFlags[flag] == false {
            EmptyView()
        } else {
            switch node.type {
            case "column":
                VStack(alignment: .leading, spacing: 10) {
                    ForEach(node.children ?? []) { child in
                        render(node: child)
                    }
                }
                .padding(12)

            case "row":
                HStack(spacing: 10) {
                    ForEach(node.children ?? []) { child in
                        render(node: child)
                    }
                }

            case "text":
                Text(node.text ?? "")
                    .foregroundColor(.white)

            case "image":
                if let raw = node.imageUrl, let url = URL(string: raw) {
                    AsyncImage(url: url) { image in
                        image.resizable().scaledToFill()
                    } placeholder: {
                        Color.gray.opacity(0.25)
                    }
                    .frame(height: 150)
                    .clipped()
                    .cornerRadius(12)
                }

            case "button":
                Button(node.text ?? "Action") {
                    onButtonTap?(node)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .background(Color(red: 0.024, green: 0.714, blue: 0.831))
                .foregroundColor(Color(red: 0.059, green: 0.09, blue: 0.165))
                .cornerRadius(10)

            case "card":
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(node.children ?? []) { child in
                        render(node: child)
                    }
                }
                .padding(16)
                .background(Color(red: 0.118, green: 0.161, blue: 0.231))
                .cornerRadius(14)

            case "banner":
                VStack(alignment: .leading, spacing: 4) {
                    Text(node.text ?? "").fontWeight(.semibold).foregroundColor(.white)
                    if let sub = node.subtitle {
                        Text(sub).font(.caption).foregroundColor(Color.white.opacity(0.75))
                    }
                }
                .padding(14)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color(red: 0.118, green: 0.161, blue: 0.231))
                .cornerRadius(12)

            default:
                EmptyView()
            }
        }
    }
}
