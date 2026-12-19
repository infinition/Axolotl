import Foundation

/// Only fixed media operations are sent to the active Safari tab.
public enum SafariMedia {
    public enum Command {
        case read, toggle, previous, next, pip, seek(Double)
    }

    public static func script(_ command: Command) -> String {
        let operation: String
        switch command {
        case .read: operation = ""
        case .toggle: operation = "if (m.paused) m.play(); else m.pause()"
        case .seek(let seconds): operation = seconds.isFinite ? "m.currentTime = \(max(0, seconds))" : ""
        case .next: operation = "skip('.ytp-next-button', 15)"
        case .previous: operation = "skip('.ytp-prev-button', -15)"
        case .pip:
            operation = """
            if (m.tagName === 'VIDEO') {
                const mode = inPip() ? 'inline' : 'picture-in-picture'
                const native = typeof m.webkitSetPresentationMode === 'function'
                if (native && (!m.webkitSupportsPresentationMode || m.webkitSupportsPresentationMode(mode))) {
                    m.webkitSetPresentationMode(mode)
                } else if (document.pictureInPictureElement === m) {
                    document.exitPictureInPicture()
                } else if (m.requestPictureInPicture) {
                    m.requestPictureInPicture().catch(() => {})
                }
            }
            """
        }

        return """
        (() => {
            const elements = Array.from(document.querySelectorAll('video,audio'))
                .filter(item => item.readyState > 0 && !item.ended)
            const m = elements.find(item => !item.paused && !item.muted)
                || elements.find(item => !item.paused) || elements[0]
            if (!m) return ''
            const inPip = () => m.webkitPresentationMode === 'picture-in-picture'
                || document.pictureInPictureElement === m
            const yt = location.hostname === 'youtube.com' || location.hostname.endsWith('.youtube.com')
            function skip(selector, delta) {
                const b = yt && document.querySelector(selector)
                if (b && !b.disabled && b.getClientRects().length) b.click()
                else m.currentTime = Math.max(0, m.currentTime + delta)
            }
            \(operation)
            const meta = navigator.mediaSession && navigator.mediaSession.metadata
            const images = meta && meta.artwork || []
            const last = images.length && images[images.length - 1]
            const video = m.tagName === 'VIDEO' && m.videoWidth > 0
            let artwork = last && last.src || m.poster || ''
            if (yt && !artwork) {
                const id = new URLSearchParams(location.search).get('v')
                if (id && /^[a-zA-Z0-9_-]{11}$/.test(id)) artwork = 'https://i.ytimg.com/vi/' + id + '/hqdefault.jpg'
            }
            return JSON.stringify({
                title: (meta && meta.title || document.title || location.hostname).slice(0,300),
                artist: (meta && meta.artist || '').slice(0,180),
                album: (meta && meta.album || '').slice(0,180),
                position: Number.isFinite(m.currentTime) ? m.currentTime : 0,
                duration: Number.isFinite(m.duration) ? m.duration : 0,
                playing: !m.paused, video, pip: inPip(), rate: m.playbackRate || 1,
                artwork: yt ? artwork.slice(0,1200) : ''
            })
        })()
        """
    }
}
