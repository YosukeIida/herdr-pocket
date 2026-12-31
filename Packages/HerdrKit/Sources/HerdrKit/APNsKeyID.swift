public struct APNsKeyID {
    private var automatic = ""
    private var manual: String?

    public init() {}

    public var value: String {
        get { manual ?? automatic }
        set {
            if newValue != value { manual = newValue }
        }
    }

    public mutating func select(_ filename: String) {
        if manual == "" { manual = nil }
        automatic = filename.wholeMatch(of: #/AuthKey_([A-Z0-9]{10})(?: [0-9]+)?\.p8/#).map { String($0.1) } ?? ""
    }
}
