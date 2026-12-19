import AxolotlModules
import JavaScriptCore
import XCTest

final class SafariMediaTests: XCTestCase {
    func testYouTubeControlsTargetPlayingVideo() throws {
        let js = try XCTUnwrap(JSContext())
        js.evaluateScript("""
        const video = {readyState:4, tagName:'VIDEO', videoWidth:1280, currentTime:3, duration:90,
            paused:false, playbackRate:1.5, pause(){this.paused=true}, play(){this.paused=false},
            webkitSetPresentationMode(mode){this.webkitPresentationMode=mode}}
        const document = {title:'Example', querySelectorAll:() => [video, {readyState:4, paused:true}],
            querySelector:() => null}
        const navigator = {mediaSession:{metadata:{title:'Track',artist:'Artist'}}}
        const location = {hostname:'www.youtube.com',search:''}
        function URLSearchParams() { this.get = () => 'abcdefg1234' }
        """)
        func invoke(_ action: SafariMedia.Command) throws -> [String: Any] {
            let text = try XCTUnwrap(js.evaluateScript(SafariMedia.script(action))?.toString())
            XCTAssertNil(js.exception)
            return try XCTUnwrap(JSONSerialization.jsonObject(with: Data(text.utf8)) as? [String: Any])
        }
        let first = try invoke(.read)
        XCTAssertEqual(first["title"] as? String, "Track")
        XCTAssertEqual(first["artwork"] as? String, "https://i.ytimg.com/vi/abcdefg1234/hqdefault.jpg")
        XCTAssertEqual(try invoke(.pip)["pip"] as? Bool, true)
        XCTAssertEqual(try invoke(.pip)["pip"] as? Bool, false)
        XCTAssertEqual(try invoke(.toggle)["playing"] as? Bool, false)
        XCTAssertEqual(try invoke(.toggle)["playing"] as? Bool, true)
        XCTAssertEqual(try invoke(.seek(15))["position"] as? Int, 15)
        XCTAssertEqual(try invoke(.next)["position"] as? Int, 30)
        XCTAssertEqual(try invoke(.previous)["position"] as? Int, 15)
        js.evaluateScript("document.querySelectorAll=() => []")
        XCTAssertEqual(js.evaluateScript(SafariMedia.script(.read))?.toString(), "")
    }
}
