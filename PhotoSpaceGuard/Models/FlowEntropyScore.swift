import Foundation

/// Sequence-surprise score for treating a photo library as a temporal language model.
public struct FlowEntropyScore: Codable, Hashable, Identifiable, Sendable {
    public var id: String { assetID }

    public let assetID: String
    public let sequenceIndex: Int
    public let token: String
    public let previousToken: String?
    public let nextToken: String?
    public let entropyBits: Double
    public let forwardEntropyBits: Double
    public let backwardEntropyBits: Double
    public let localOutlierScore: Double
    public let deletionPrior: Double
    public let reasons: [String]

    public init(
        assetID: String,
        sequenceIndex: Int,
        token: String,
        previousToken: String?,
        nextToken: String? = nil,
        entropyBits: Double,
        forwardEntropyBits: Double? = nil,
        backwardEntropyBits: Double? = nil,
        localOutlierScore: Double? = nil,
        deletionPrior: Double,
        reasons: [String]
    ) {
        self.assetID = assetID
        self.sequenceIndex = sequenceIndex
        self.token = token
        self.previousToken = previousToken
        self.nextToken = nextToken
        self.entropyBits = entropyBits
        self.forwardEntropyBits = forwardEntropyBits ?? entropyBits
        self.backwardEntropyBits = backwardEntropyBits ?? entropyBits
        self.localOutlierScore = localOutlierScore ?? entropyBits
        self.deletionPrior = deletionPrior
        self.reasons = reasons
    }
}
