// If you want to use Phoenix channels, run `mix help phx.gen.channel`
// to get started and then uncomment the line below.
// import "./user_socket.js"

// You can include dependencies in two ways.
//
// The simplest option is to put them in assets/vendor and
// import them using relative paths:
//
//     import "../vendor/some-package.js"
//
// Alternatively, you can `npm install some-package --prefix assets` and import
// them using a path starting with the package name:
//
//     import "some-package"
//
// If you have dependencies that try to import CSS, esbuild will generate a separate `app.css` file.
// To load it, simply add a second `<link>` to your `root.html.heex` file.

// Include phoenix_html to handle method=PUT/DELETE in forms and buttons.
import "phoenix_html"
// Establish Phoenix Socket and LiveView configuration.
import {Socket} from "phoenix"
import {LiveSocket} from "phoenix_live_view"
import {hooks as colocatedHooks} from "phoenix-colocated/jeoparty"
import topbar from "../vendor/topbar"
import {RecentlyKnightedArena} from "./recently_knighted"
import {SignaturePad} from "./signature_pad"

const CopyInviteLink = {
  mounted() {
    const status = this.el.querySelector("[aria-live]")
    this.el.addEventListener("click", async event => {
      if (event.metaKey || event.ctrlKey || event.shiftKey || event.altKey) return
      event.preventDefault()
      try {
        await navigator.clipboard.writeText(this.el.href)
        status.textContent = "Copied!"
      } catch {
        window.prompt("Copy this invitation link:", this.el.href)
      }
    })
  }
}

// Paired with the server's 2.4-unit knight step: interpolation keeps motion
// smooth while the lower update rate crosses the arena in about 4.2 seconds.
const KNIGHT_MOVEMENT_INTERVAL_MS = 120

const GamepadDPad = {
  mounted() {
    const center = this.el
    const dpad = this.el.parentElement
    let pointerId = null
    let last = null
    let repeatTimer = null
    let repeatedValue = null
    let inputInFlight = false
    let pendingInput = null
    const listeners = new AbortController()
    const listen = (target, event, handler, options = {}) =>
      target.addEventListener(event, handler, {...options, signal: listeners.signal})
    const stopRepeat = () => {
      window.clearInterval(repeatTimer)
      repeatTimer = null
      repeatedValue = null
    }
    const sendValue = value => {
      if (Math.hypot(value[0], value[1]) < 0.18) {
        stopRepeat()
        return
      }

      repeatedValue = value
      if (repeatTimer) return

      const dispatchPosition = value => {
        if (inputInFlight) {
          pendingInput = value
          return
        }

        inputInFlight = true
        pushJoystick(this, value[0], value[1], "move", () => {
          inputInFlight = false
          if (!pendingInput) return
          const nextInput = pendingInput
          pendingInput = null
          dispatchPosition(nextInput)
        })
      }
      const sendPosition = () => dispatchPosition(repeatedValue)
      sendPosition()
      repeatTimer = window.setInterval(sendPosition, KNIGHT_MOVEMENT_INTERVAL_MS)
    }
    const move = event => {
      const bounds = dpad.getBoundingClientRect()
      const limit = Math.min(bounds.width, bounds.height) / 2
      const x = event.clientX - (bounds.left + bounds.width / 2)
      const y = event.clientY - (bounds.top + bounds.height / 2)
      const distance = Math.min(limit, Math.hypot(x, y))
      const angle = Math.atan2(y, x)
      const nextX = Math.cos(angle) * distance
      const nextY = Math.sin(angle) * distance
      const value = [nextX / limit, nextY / limit]
      if (!last || Math.abs(value[0] - last[0]) > 0.03 || Math.abs(value[1] - last[1]) > 0.03) {
        last = value
        sendValue(value)
      }
    }
    const reset = () => {
      if (pointerId === null && last?.[0] === 0 && last?.[1] === 0) return
      pointerId = null
      last = [0, 0]
      stopRepeat()
      pendingInput = null
      pushJoystick(this, 0, 0, "cancel")
    }
    listen(center, "pointerdown", event => {
      event.preventDefault()
      pointerId = event.pointerId
      center.setPointerCapture(event.pointerId)
      move(event)
    })
    listen(center, "pointermove", event => {
      if (event.pointerId === pointerId) move(event)
    })
    listen(center, "pointerup", reset)
    listen(center, "pointercancel", reset)
    listen(center, "lostpointercapture", reset)
    listen(window, "blur", reset)
    listen(window, "pagehide", reset)
    listen(document, "visibilitychange", () => { if (document.hidden) reset() })
    this.reset = reset
    this.cleanup = () => {
      stopRepeat()
      listeners.abort()
    }
  },
  disconnected() {
    this.reset?.()
  },
  destroyed() {
    this.reset?.()
    this.cleanup?.()
  }
}

function pushJoystick(hook, x, y, phase = "move", onReply) {
  hook.pushEvent(hook.el.dataset.inputEvent, {input: "joystick", x, y, phase}, onReply)
}

const GamepadButton = {
  mounted() {
    const listeners = new AbortController()
    const listen = (target, event, handler, options = {}) =>
      target.addEventListener(event, handler, {...options, signal: listeners.signal})
    const activePointers = new Set()
    const send = phase => this.pushEvent(this.el.dataset.inputEvent, {
      input: this.el.dataset.input,
      phase
    })
    const release = event => {
      if (event && !activePointers.has(event.pointerId)) return
      if (event) activePointers.delete(event.pointerId)
      if (activePointers.size === 0) send(event?.type === "pointerup" ? "up" : "cancel")
    }
    const cancelAll = () => {
      if (activePointers.size === 0) return
      activePointers.clear()
      send("cancel")
    }
    listen(this.el, "pointerdown", event => {
      event.preventDefault()
      activePointers.add(event.pointerId)
      this.el.setPointerCapture(event.pointerId)
      send("down")
    })
    listen(this.el, "pointerup", release)
    listen(this.el, "pointercancel", release)
    listen(this.el, "lostpointercapture", release)
    listen(window, "blur", cancelAll)
    listen(window, "pagehide", cancelAll)
    listen(document, "visibilitychange", () => { if (document.hidden) cancelAll() })
    this.cancelAll = cancelAll
    this.cleanup = () => listeners.abort()
  },
  disconnected() { this.cancelAll?.() },
  destroyed() {
    this.cancelAll?.()
    this.cleanup?.()
  }
}

const PlayerGameButton = {
  mounted() {
    this.listeners = new AbortController()
    this.activePointers = new Set()
    this.pendingClicks = 0
    this.confirmedClicks = null

    const listen = (event, handler, options = {}) =>
      this.el.addEventListener(event, handler, {
        ...options,
        signal: this.listeners.signal,
      })

    const renderFeedback = () => {
      const targetId = this.el.dataset.feedbackTarget
      if (!targetId) return

      const target = document.getElementById(targetId)
      if (!target) return

      if (this.confirmedClicks === null) {
        this.confirmedClicks = Number(target.dataset.clicks || target.textContent.trim())
      }

      target.textContent = String(this.confirmedClicks + this.pendingClicks)
    }

    const sendClick = () => {
      this.pendingClicks += 1
      renderFeedback()

      this.pushEvent(
        this.el.dataset.clickEvent,
        {input: this.el.dataset.clickInput},
        reply => {
          this.pendingClicks = Math.max(0, this.pendingClicks - 1)

          if (Number.isInteger(reply?.round_clicks)) {
            this.confirmedClicks = reply.round_clicks
          }

          renderFeedback()
        },
      )
    }

    const release = event => {
      if (event) this.activePointers.delete(event.pointerId)

      if (this.activePointers.size === 0) {
        this.el.classList.remove("player-game-button-pressed")
      }
    }

    listen("pointerdown", event => {
      if (event.pointerType === "mouse" && event.button !== 0) return

      event.preventDefault()
      this.activePointers.add(event.pointerId)
      this.el.setPointerCapture(event.pointerId)
      this.el.classList.add("player-game-button-pressed")
      sendClick()
    })
    listen("pointerup", release)
    listen("pointercancel", release)
    listen("lostpointercapture", release)
    listen("click", event => {
      event.preventDefault()
      event.stopImmediatePropagation()

      // Keyboard-generated clicks have no pointer click count.
      if (event.detail === 0) sendClick()
    })

    this.releaseAll = () => {
      this.activePointers.clear()
      this.el.classList.remove("player-game-button-pressed")
    }
    window.addEventListener("blur", this.releaseAll, {signal: this.listeners.signal})
  },
  disconnected() {
    this.releaseAll?.()
  },
  destroyed() {
    this.releaseAll?.()
    this.listeners?.abort()
  },
}

const RaceStartSound = {
  mounted() {
    this.audioContext = null
    this.unlock = () => {
      const AudioContext = window.AudioContext || window.webkitAudioContext
      if (!AudioContext) return
      this.audioContext ||= new AudioContext()
      this.audioContext.resume()
    }
    document.addEventListener("pointerdown", this.unlock, {once: true, passive: true})
    this.handleEvent("race-started", () => this.play())
  },
  play() {
    const AudioContext = window.AudioContext || window.webkitAudioContext
    if (!AudioContext) return

    this.audioContext ||= new AudioContext()
    const context = this.audioContext
    context.resume()

    const start = context.currentTime
    const oscillator = context.createOscillator()
    const oscillatorGain = context.createGain()
    oscillator.type = "sawtooth"
    oscillator.frequency.setValueAtTime(180, start)
    oscillator.frequency.exponentialRampToValueAtTime(70, start + 0.24)
    oscillatorGain.gain.setValueAtTime(0.32, start)
    oscillatorGain.gain.exponentialRampToValueAtTime(0.001, start + 0.24)
    oscillator.connect(oscillatorGain).connect(context.destination)
    oscillator.start(start)
    oscillator.stop(start + 0.24)

    const buffer = context.createBuffer(1, context.sampleRate * 0.08, context.sampleRate)
    const noise = buffer.getChannelData(0)
    for (let index = 0; index < noise.length; index += 1) {
      noise[index] = (Math.random() * 2 - 1) * (1 - index / noise.length)
    }
    const noiseSource = context.createBufferSource()
    const noiseGain = context.createGain()
    noiseGain.gain.setValueAtTime(0.45, start)
    noiseGain.gain.exponentialRampToValueAtTime(0.001, start + 0.08)
    noiseSource.buffer = buffer
    noiseSource.connect(noiseGain).connect(context.destination)
    noiseSource.start(start)
  },
  destroyed() {
    document.removeEventListener("pointerdown", this.unlock)
    this.audioContext?.close()
  }
}

const DailyDoubleSound = {
  mounted() {
    this.audioContext = null
    this.unlock = () => {
      const AudioContext = window.AudioContext || window.webkitAudioContext
      if (!AudioContext) return
      this.audioContext ||= new AudioContext()
      this.audioContext.resume()
    }
    document.addEventListener("pointerdown", this.unlock, {once: true, passive: true})
    this.handleEvent("daily-double-revealed", () => this.play())
    this.handleEvent("test-tv-sound", () => this.play())
    this.testSound = () => this.play()
    window.addEventListener("test-tv-sound", this.testSound)
  },
  play() {
    const AudioContext = window.AudioContext || window.webkitAudioContext
    if (!AudioContext) return

    this.audioContext ||= new AudioContext()
    const context = this.audioContext
    context.resume()

    const start = context.currentTime
    const notes = [392, 523.25, 659.25, 783.99]

    notes.forEach((frequency, index) => {
      const noteStart = start + index * 0.16
      const oscillator = context.createOscillator()
      const gain = context.createGain()
      oscillator.type = index === notes.length - 1 ? "square" : "triangle"
      oscillator.frequency.setValueAtTime(frequency, noteStart)
      gain.gain.setValueAtTime(0.0001, noteStart)
      gain.gain.exponentialRampToValueAtTime(0.24, noteStart + 0.025)
      gain.gain.exponentialRampToValueAtTime(0.0001, noteStart + 0.38)
      oscillator.connect(gain).connect(context.destination)
      oscillator.start(noteStart)
      oscillator.stop(noteStart + 0.4)
    })
  },
  destroyed() {
    document.removeEventListener("pointerdown", this.unlock)
    window.removeEventListener("test-tv-sound", this.testSound)
    this.audioContext?.close()
  },
}

const TestTVSound = {
  mounted() {
    this.el.addEventListener("click", () => window.dispatchEvent(new Event("test-tv-sound")))
  },
}

const JeopardyBuzzSound = {
  mounted() {
    this.audioContext = null
    this.unlock = () => {
      const AudioContext = window.AudioContext || window.webkitAudioContext
      if (!AudioContext) return
      this.audioContext ||= new AudioContext()
      this.audioContext.resume()
    }
    document.addEventListener("pointerdown", this.unlock, {once: true, passive: true})
    this.handleEvent("jeopardy-buzzed", () => this.play())
  },
  play() {
    const AudioContext = window.AudioContext || window.webkitAudioContext
    if (!AudioContext) return

    this.audioContext ||= new AudioContext()
    const context = this.audioContext
    context.resume()

    const start = context.currentTime
    const oscillator = context.createOscillator()
    const gain = context.createGain()
    oscillator.type = "square"
    oscillator.frequency.setValueAtTime(240, start)
    oscillator.frequency.exponentialRampToValueAtTime(170, start + 0.18)
    gain.gain.setValueAtTime(0.0001, start)
    gain.gain.exponentialRampToValueAtTime(0.28, start + 0.008)
    gain.gain.setValueAtTime(0.28, start + 0.11)
    gain.gain.exponentialRampToValueAtTime(0.0001, start + 0.2)
    oscillator.connect(gain).connect(context.destination)
    oscillator.start(start)
    oscillator.stop(start + 0.2)
  },
  destroyed() {
    document.removeEventListener("pointerdown", this.unlock)
    this.audioContext?.close()
  },
}

const JeopardyResultSound = {
  mounted() {
    this.sounds = {
      correct: new Audio("https://www.myinstants.com/media/sounds/rightanswer.mp3"),
      incorrect: new Audio("https://www.myinstants.com/media/sounds/jeopardy-incorrect-answer.mp3"),
    }
    this.unlock = () => {
      Object.values(this.sounds).forEach(sound => {
        sound.muted = true
        sound.play().then(() => {
          sound.pause()
          sound.currentTime = 0
          sound.muted = false
        }).catch(() => { sound.muted = false })
      })
    }
    document.addEventListener("pointerdown", this.unlock, {once: true, passive: true})
    this.handleEvent("jeopardy-result", ({result}) => this.play(result))
  },
  play(result) {
    const sound = this.sounds[result]
    if (!sound) return
    sound.currentTime = 0
    sound.play().catch(error => console.warn("Unable to play Jeopardy result sound", error))
  },
  destroyed() {
    document.removeEventListener("pointerdown", this.unlock)
    Object.values(this.sounds).forEach(sound => sound.pause())
  },
}

const RemoteStartTimer = {
  mounted() {
    this.renderTime = () => {
      const deadlineAt = Number(this.el.dataset.deadlineAtMs)
      const remainingSeconds = Math.max(0, deadlineAt - Date.now()) / 1000
      this.el.textContent = remainingSeconds.toFixed(1)
    }

    this.renderTime()
    this.timer = window.setInterval(this.renderTime, 100)
  },
  destroyed() {
    window.clearInterval(this.timer)
  },
}

const csrfToken = document.querySelector("meta[name='csrf-token']").getAttribute("content")
const liveSocket = new LiveSocket("/live", Socket, {
  longPollFallbackMs: 2500,
  params: {_csrf_token: csrfToken},
  hooks: {...colocatedHooks, GamepadDPad, GamepadButton, PlayerGameButton, RaceStartSound, DailyDoubleSound, JeopardyBuzzSound, JeopardyResultSound, TestTVSound, RemoteStartTimer, RecentlyKnightedArena, SignaturePad, CopyInviteLink},
})

// Show progress bar on live navigation and form submits
topbar.config({barColors: {0: "#29d"}, shadowColor: "rgba(0, 0, 0, .3)"})
window.addEventListener("phx:page-loading-start", _info => topbar.show(300))
window.addEventListener("phx:page-loading-stop", _info => topbar.hide())

// connect if there are any LiveViews on the page
liveSocket.connect()

// expose liveSocket on window for web console debug logs and latency simulation:
// >> liveSocket.enableDebug()
// >> liveSocket.enableLatencySim(1000)  // enabled for duration of browser session
// >> liveSocket.disableLatencySim()
window.liveSocket = liveSocket

// The lines below enable quality of life phoenix_live_reload
// development features:
//
//     1. stream server logs to the browser console
//     2. click on elements to jump to their definitions in your code editor
//
if (process.env.NODE_ENV === "development") {
  window.addEventListener("phx:live_reload:attached", ({detail: reloader}) => {
    // Enable server log streaming to client.
    // Disable with reloader.disableServerLogs()
    reloader.enableServerLogs()

    // Open configured PLUG_EDITOR at file:line of the clicked element's HEEx component
    //
    //   * click with "c" key pressed to open at caller location
    //   * click with "d" key pressed to open at function component definition location
    let keyDown
    window.addEventListener("keydown", e => keyDown = e.key)
    window.addEventListener("keyup", _e => keyDown = null)
    window.addEventListener("click", e => {
      if(keyDown === "c"){
        e.preventDefault()
        e.stopImmediatePropagation()
        reloader.openEditorAtCaller(e.target)
      } else if(keyDown === "d"){
        e.preventDefault()
        e.stopImmediatePropagation()
        reloader.openEditorAtDef(e.target)
      }
    }, true)

    window.liveReloader = reloader
  })
}
