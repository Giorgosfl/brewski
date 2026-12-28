extension CatalogItem.Kind {
    /// Goes with every command about an item, because the same name can exist as both.
    var brewOption: String {
        switch self {
        case .app: "--cask"
        case .commandLineTool: "--formula"
        }
    }
}
