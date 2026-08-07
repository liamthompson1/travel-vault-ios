import Foundation

struct LegacyHiveCountdownRecord: Equatable, Sendable {
    let id: String
    let title: String
    let type: String
    let startDate: Date
    let imageFilename: String?
}

struct LegacyHiveCountdownReadResult: Sendable {
    let countdowns: [LegacyHiveCountdownRecord]
    let validFrameCount: Int
    let discardedValueCount: Int
    let stoppedAtInvalidFrame: Bool
}

/// A deliberately narrow, read-only decoder for the unencrypted Hive 2.2.3
/// box written by the previous Flutter app. It understands only the value
/// types and adapters reachable from `CountdownCache`.
struct LegacyHiveCountdownReader {
    private static let boxFilename = "hive-countdown-storage.hive"
    private static let countdownAdapterTypeID: UInt8 = 33 // Hive type 1 + 32

    static func boxURLInDocuments(
        fileManager: FileManager = .default
    ) throws -> URL {
        let documents = try fileManager.url(
            for: .documentDirectory,
            in: .userDomainMask,
            appropriateFor: nil,
            create: false
        )
        return documents.appendingPathComponent(Self.boxFilename)
    }

    func readFromDocuments(
        fileManager: FileManager = .default
    ) throws -> LegacyHiveCountdownReadResult {
        let boxURL = try Self.boxURLInDocuments(fileManager: fileManager)
        let data = try Data(contentsOf: boxURL, options: .mappedIfSafe)
        return try decode(data)
    }

    func decode(_ data: Data) throws -> LegacyHiveCountdownReadResult {
        var offset = 0
        var validFrameCount = 0
        var stoppedAtInvalidFrame = false
        var latestValues: [HiveKey: HiveValue] = [:]

        while offset < data.count {
            guard data.count - offset >= 4 else {
                stoppedAtInvalidFrame = true
                break
            }

            let frameLength = Int(Self.uint32(in: data, at: offset))
            guard frameLength >= 8, frameLength <= data.count - offset else {
                stoppedAtInvalidFrame = true
                break
            }

            let checksumOffset = offset + frameLength - 4
            let expectedChecksum = Self.uint32(in: data, at: checksumOffset)
            let actualChecksum = Self.crc32(
                data,
                range: offset..<(offset + frameLength - 4)
            )
            guard actualChecksum == expectedChecksum else {
                stoppedAtInvalidFrame = true
                break
            }

            do {
                var reader = HiveBinaryReader(
                    data: data,
                    offset: offset + 4,
                    limit: checksumOffset
                )
                let key = try reader.readKey()
                if reader.isAtEnd {
                    latestValues.removeValue(forKey: key)
                } else {
                    latestValues[key] = try reader.readValue()
                    guard reader.isAtEnd else { throw HiveDecodeError.invalidValue }
                }
                validFrameCount += 1
            } catch {
                stoppedAtInvalidFrame = true
                break
            }

            offset += frameLength
        }

        let countdowns = latestValues.values.compactMap(Self.countdown(from:))
        return LegacyHiveCountdownReadResult(
            countdowns: countdowns,
            validFrameCount: validFrameCount,
            discardedValueCount: latestValues.count - countdowns.count,
            stoppedAtInvalidFrame: stoppedAtInvalidFrame
        )
    }

    private static func countdown(from value: HiveValue) -> LegacyHiveCountdownRecord? {
        guard case let .object(typeID, fields) = value,
              typeID == countdownAdapterTypeID,
              case let .string(id)? = fields[0],
              case let .string(title)? = fields[1],
              case let .enumeration(typeID: 34, value: typeValue)? = fields[2],
              case let .integer(startMilliseconds)? = fields[3] else {
            return nil
        }

        let type: String
        switch typeValue {
        case 0: type = "trip"
        case 1: type = "concert"
        case 2: type = "party"
        case 3: type = "birthday"
        case 4: type = "christmas"
        case 5: type = "newYear"
        case 6: type = "valentines"
        case 7: type = "halloween"
        case 8: type = "bankHoliday"
        case 9: type = "other"
        case 10: type = "specialEvent"
        default: type = "other"
        }

        let imageFilename: String?
        if case let .string(filename)? = fields[6], !filename.isEmpty {
            imageFilename = URL(fileURLWithPath: filename).lastPathComponent
        } else {
            imageFilename = nil
        }

        return LegacyHiveCountdownRecord(
            id: id,
            title: title,
            type: type,
            startDate: Date(timeIntervalSince1970: Double(startMilliseconds) / 1_000),
            imageFilename: imageFilename
        )
    }

    private static func uint32(in data: Data, at offset: Int) -> UInt32 {
        UInt32(data[offset])
            | UInt32(data[offset + 1]) << 8
            | UInt32(data[offset + 2]) << 16
            | UInt32(data[offset + 3]) << 24
    }

    private static func crc32(_ data: Data, range: Range<Int>) -> UInt32 {
        var crc = UInt32.max
        for index in range {
            crc ^= UInt32(data[index])
            for _ in 0..<8 {
                crc = (crc & 1) == 1
                    ? (crc >> 1) ^ 0xEDB8_8320
                    : crc >> 1
            }
        }
        return crc ^ UInt32.max
    }
}

private enum HiveKey: Hashable {
    case integer(UInt32)
    case string(String)
}

private indirect enum HiveValue {
    case null
    case integer(Int64)
    case double(Double)
    case bool(Bool)
    case string(String)
    case bytes(Data)
    case list([HiveValue])
    case map([(HiveValue, HiveValue)])
    case object(typeID: UInt8, fields: [UInt8: HiveValue])
    case enumeration(typeID: UInt8, value: UInt8)
}

private enum HiveDecodeError: Error {
    case insufficientData
    case invalidKey
    case invalidString
    case invalidValue
    case unsupportedAdapter(UInt8)
}

private struct HiveBinaryReader {
    let data: Data
    var offset: Int
    let limit: Int

    var isAtEnd: Bool { offset == limit }

    mutating func readKey() throws -> HiveKey {
        switch try readByte() {
        case 0:
            return .integer(try readUInt32())
        case 1:
            let length = Int(try readByte())
            return .string(try readString(byteCount: length))
        default:
            throw HiveDecodeError.invalidKey
        }
    }

    mutating func readValue(typeID: UInt8? = nil) throws -> HiveValue {
        let resolvedTypeID = try typeID ?? readByte()
        switch resolvedTypeID {
        case 0:
            return .null
        case 1:
            return .integer(try readInteger())
        case 2:
            return .double(try readDouble())
        case 3:
            return .bool(try readByte() > 0)
        case 4:
            return .string(try readString())
        case 5:
            return .bytes(try readData())
        case 6:
            let count = try readCount()
            return .list(try (0..<count).map { _ in
                .integer(try readInteger())
            })
        case 7:
            let count = try readCount()
            return .list(try (0..<count).map { _ in .double(try readDouble()) })
        case 8:
            let count = try readCount()
            return .list(try (0..<count).map { _ in .bool(try readByte() > 0) })
        case 9:
            let count = try readCount()
            return .list(try (0..<count).map { _ in .string(try readString()) })
        case 10:
            let count = try readCount()
            return .list(try (0..<count).map { _ in try readValue() })
        case 11:
            let count = try readCount()
            return .map(try (0..<count).map { _ in
                (try readValue(), try readValue())
            })
        case 12:
            return try readHiveList()
        case 33:
            return try readObject(typeID: resolvedTypeID)
        case 34, 35, 36, 62:
            return .enumeration(typeID: resolvedTypeID, value: try readByte())
        default:
            throw HiveDecodeError.unsupportedAdapter(resolvedTypeID)
        }
    }

    private mutating func readObject(typeID: UInt8) throws -> HiveValue {
        let fieldCount = Int(try readByte())
        var fields: [UInt8: HiveValue] = [:]
        fields.reserveCapacity(fieldCount)
        for _ in 0..<fieldCount {
            fields[try readByte()] = try readValue()
        }
        return .object(typeID: typeID, fields: fields)
    }

    private mutating func readHiveList() throws -> HiveValue {
        let count = try readCount()
        let boxNameLength = Int(try readByte())
        _ = try readString(byteCount: boxNameLength)
        for _ in 0..<count {
            _ = try readKey()
        }
        return .list([])
    }

    private mutating func readCount() throws -> Int {
        let count = Int(try readUInt32())
        guard count <= limit - offset else { throw HiveDecodeError.insufficientData }
        return count
    }

    private mutating func readData() throws -> Data {
        let length = try readCount()
        return try take(length)
    }

    private mutating func readString(byteCount: Int? = nil) throws -> String {
        let length = try byteCount ?? readCount()
        let bytes = try take(length)
        guard let value = String(data: bytes, encoding: .utf8) else {
            throw HiveDecodeError.invalidString
        }
        return value
    }

    private mutating func readByte() throws -> UInt8 {
        guard offset < limit else { throw HiveDecodeError.insufficientData }
        defer { offset += 1 }
        return data[offset]
    }

    private mutating func readUInt32() throws -> UInt32 {
        let bytes = try take(4)
        return UInt32(bytes[bytes.startIndex])
            | UInt32(bytes[bytes.startIndex + 1]) << 8
            | UInt32(bytes[bytes.startIndex + 2]) << 16
            | UInt32(bytes[bytes.startIndex + 3]) << 24
    }

    private mutating func readDouble() throws -> Double {
        let bytes = try take(8)
        var bits: UInt64 = 0
        for index in 0..<8 {
            bits |= UInt64(bytes[bytes.startIndex + index]) << UInt64(index * 8)
        }
        return Double(bitPattern: bits)
    }

    private mutating func readInteger() throws -> Int64 {
        let value = try readDouble()
        guard value.isFinite,
              value >= Double(Int64.min),
              value < Double(Int64.max) else {
            throw HiveDecodeError.invalidValue
        }
        return Int64(value)
    }

    private mutating func take(_ count: Int) throws -> Data {
        guard count >= 0, offset <= limit - count else {
            throw HiveDecodeError.insufficientData
        }
        defer { offset += count }
        return data.subdata(in: offset..<(offset + count))
    }
}
