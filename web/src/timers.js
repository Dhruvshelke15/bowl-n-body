// Cooking timers. A web page can not ring while the phone is locked, so the screen is kept on until they end
import { useEffect, useState } from "preact/hooks"

const timers = new Map()
const listeners = new Set()
const tell = () => listeners.forEach((f) => f())
let audio, lock

const running = () => [...timers.values()].some((t) => !t.done)
async function keepAwake() {
  if (!running()) { lock?.release().catch(() => {}); lock = null; return }
  if (document.visibilityState !== "visible" || (lock && !lock.released)) return
  try { lock = await navigator.wakeLock?.request("screen") } catch { lock = null }
}
document.addEventListener("visibilitychange", keepAwake)

export function startTimer(id, dish, seconds) {
  // Sound is only allowed after a tap, so get it ready now
  try { audio ??= new AudioContext(); audio.resume() } catch { audio = null }
  const timer = { dish, end: Date.now() + seconds * 1000, done: false }
  timer.wait = setTimeout(() => { timer.done = true; ring(); keepAwake(); tell() }, seconds * 1000)
  timers.set(id, timer)
  keepAwake()
  tell()
}
export function stopTimer(id) {
  clearTimeout(timers.get(id)?.wait)
  timers.delete(id)
  keepAwake()
  tell()
}
export const stopAll = () => [...timers.keys()].forEach(stopTimer)

function ring() {
  navigator.vibrate?.([400, 200, 400, 200, 400])
  if (!audio) return
  for (let i = 0; i < 6; i++) {
    const tone = audio.createOscillator(), volume = audio.createGain(), at = audio.currentTime + i * 0.5
    tone.frequency.value = 880
    volume.gain.setValueAtTime(0.4, at)
    volume.gain.exponentialRampToValueAtTime(0.001, at + 0.35)
    tone.connect(volume).connect(audio.destination)
    tone.start(at)
    tone.stop(at + 0.4)
  }
}

export function useTimers() {
  const [, again] = useState(0)
  useEffect(() => {
    const f = () => again((x) => x + 1)
    listeners.add(f)
    return () => listeners.delete(f)
  }, [])
  return timers
}
