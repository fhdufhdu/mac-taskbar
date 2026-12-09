import Foundation

/// 앱 위치를 나타내는 URL을 같은 앱끼리 같은 값으로 맞춥니다.
public enum DockURL {
    /// `URL`, `file:` 문자열, 경로 문자열을 표준화한 파일 URL로 바꿉니다. 그 밖의 값은 nil입니다.
    public static func normalized(_ value: Any?) -> URL? {
        let url: URL? = switch value {
        case let url as URL: url
        case let string as String:
            string.hasPrefix("file:") ? URL(string: string) : URL(fileURLWithPath: string)
        default: nil
        }
        return url?.standardizedFileURL
    }

    /// 같은 앱을 가리키는 URL은 같은 경로가 됩니다. 끝의 슬래시와 `..` 같은 표기 차이를 없앱니다.
    public static func path(of url: URL) -> String {
        url.standardizedFileURL.path
    }
}
