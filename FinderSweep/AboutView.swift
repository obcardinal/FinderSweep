import Accessibility
import AppKit

@MainActor
enum FinderSweepAboutPanel {
    private struct Contact {
        let label: String
        let url: URL
        let imageName: String
    }

    private static let contacts = [
        Contact(
            label: "Telegram", url: URL(string: "https://t.me/ob_cardinal")!,
            imageName: "AboutTelegram"),
        Contact(label: "X", url: URL(string: "https://x.com/obcardinal")!, imageName: "AboutX"),
        Contact(
            label: "LinkedIn",
            url: URL(string: "https://linkedin.com/in/oleksandr-beschasnyi")!,
            imageName: "AboutLinkedIn"
        ),
        Contact(
            label: "GitHub",
            url: URL(string: "https://github.com/obcardinal/FinderSweep")!,
            imageName: "AboutGitHub"
        ),
        Contact(
            label: "Email", url: URL(string: "mailto:ob.cardinal@icloud.com")!,
            imageName: "AboutEmail"),
    ]

    static func present() {
        let bundle = Bundle.main
        let name =
            bundle.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String
            ?? bundle.object(forInfoDictionaryKey: "CFBundleName") as? String
            ?? "FinderSweep"
        let version = bundle.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String
        let build = bundle.object(forInfoDictionaryKey: "CFBundleVersion") as? String
        let releaseDate = build.flatMap(releaseDate(from:))

        var options: [NSApplication.AboutPanelOptionKey: Any] = [
            .applicationName: name,
            .credits: credits(releaseDate: releaseDate),
            // An empty override hides the internal build number in AppKit's panel.
            .version: "",
        ]
        if let version {
            let hasZeroPatch = version.hasSuffix(".0") && version.split(separator: ".").count == 3
            options[.applicationVersion] = hasZeroPatch ? String(version.dropLast(2)) : version
        }

        NSApp.activate()
        NSApp.orderFrontStandardAboutPanel(options: options)
    }

    private static func credits(releaseDate: Date?) -> NSAttributedString {
        let paragraphStyle = centeredParagraph()
        let baseAttributes: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: NSFont.smallSystemFontSize),
            .foregroundColor: NSColor.labelColor,
            .paragraphStyle: paragraphStyle,
        ]

        let result = NSMutableAttributedString(attributedString: spacer(height: 6))
        if let releaseDate {
            let formatter = DateFormatter()
            formatter.dateStyle = .medium
            formatter.timeZone = TimeZone(secondsFromGMT: 0)
            let date = formatter.string(from: releaseDate)
            result.append(
                NSAttributedString(string: "Released \(date)\n", attributes: baseAttributes))
            result.append(spacer(height: 15))
        }
        result.append(NSAttributedString(string: "Author\n", attributes: baseAttributes))

        var authorAttributes = baseAttributes
        authorAttributes[.foregroundColor] = NSColor.linkColor
        authorAttributes[.link] = URL(string: "https://obcardinal.com")!
        authorAttributes[.underlineStyle] = NSUnderlineStyle.single.rawValue
        result.append(
            NSAttributedString(string: "Oleksandr Beschasnyi", attributes: authorAttributes)
        )
        result.append(NSAttributedString(string: "\n", attributes: baseAttributes))

        let contactStyle = centeredParagraph()
        contactStyle.paragraphSpacingBefore = 20
        for contact in contacts {
            result.append(contactLink(contact, paragraphStyle: contactStyle))
        }
        return result
    }

    private static func centeredParagraph() -> NSMutableParagraphStyle {
        let style = NSMutableParagraphStyle()
        style.alignment = .center
        return style
    }

    private static func spacer(height: CGFloat) -> NSAttributedString {
        let style = centeredParagraph()
        style.minimumLineHeight = height
        style.maximumLineHeight = height
        return NSAttributedString(
            string: "\n",
            attributes: [
                .font: NSFont.systemFont(ofSize: 1),
                .paragraphStyle: style,
            ])
    }

    private static func contactLink(_ contact: Contact, paragraphStyle: NSParagraphStyle)
        -> NSAttributedString
    {
        let iconSize: CGFloat = 14
        let spacing: CGFloat = 18
        let itemSize = NSSize(width: iconSize + spacing, height: iconSize)
        let source =
            NSImage(named: contact.imageName)
            ?? NSImage(systemSymbolName: "link", accessibilityDescription: contact.label)
        let image = NSImage(size: itemSize, flipped: false) { rect in
            let iconRect = NSRect(x: spacing / 2, y: 0, width: iconSize, height: iconSize)
            source?.draw(in: iconRect, from: .zero, operation: .sourceOver, fraction: 1)
            NSColor.labelColor.setFill()
            rect.fill(using: .sourceIn)
            return true
        }
        image.accessibilityDescription = contact.label

        let attachment = NSTextAttachment()
        attachment.image = image
        attachment.bounds = NSRect(origin: NSPoint(x: 0, y: -iconSize / 5), size: itemSize)
        let link = NSMutableAttributedString(attachment: attachment)
        let accessibilityName = NSAttributedString.Key(
            AttributeScopes.AccessibilityAttributes.TextCustomAttribute.name
        )
        link.addAttributes(
            [
                .link: contact.url,
                .toolTip: contact.label,
                .paragraphStyle: paragraphStyle,
                accessibilityName: [contact.label],
            ], range: NSRange(location: 0, length: link.length))
        return link
    }

    private static func releaseDate(from build: String) -> Date? {
        guard build.count == 14, build.utf8.allSatisfy({ (48...57).contains($0) }) else {
            return nil
        }
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        formatter.dateFormat = "yyyyMMddHHmmss"
        formatter.isLenient = false
        return formatter.date(from: build)
    }
}
