import { useEffect, useState } from "preact/hooks"
import { Card, Confirm, Note, useApp } from "./ui.jsx"

// Chrome and Edge offer the install question early, so keep it for the button
let offer = null
const listeners = new Set()
addEventListener("beforeinstallprompt", (event) => {
  event.preventDefault()
  offer = event
  listeners.forEach((f) => f())
})
addEventListener("appinstalled", () => { offer = null; listeners.forEach((f) => f()) })

const installed = () => matchMedia("(display-mode: standalone)").matches || navigator.standalone === true
const isApple = /iPhone|iPad|iPod/.test(navigator.userAgent) || (/Mac/.test(navigator.userAgent) && navigator.maxTouchPoints > 1)

function useInstall() {
  const [, again] = useState(0)
  useEffect(() => {
    const f = () => again((x) => x + 1)
    listeners.add(f)
    return () => listeners.delete(f)
  }, [])
  return !installed() && (!!offer || isApple)
}
function install() {
  offer?.prompt()
  offer = null
  listeners.forEach((f) => f())
}

// Apple gives no install button to web pages, so iPhones get the steps
function Steps() {
  const { state } = useApp()
  return (
    <>
      <p>It opens like an app and works without internet.</p>
      {!offer && <>
        <p>Open the browser menu, tap Share, then Add to Home Screen.</p>
        <Note>{state.profile ? "The home screen app keeps its own data. Save a copy in Settings first, then open that copy in the new app."
          : "Do this first. The home screen app keeps its own data, so answers typed here do not move over."}</Note>
        <Note>Safari can delete data from sites you do not open for a week. The home screen app does not have that problem.</Note>
      </>}
    </>
  )
}
const TITLE = "Put it on your home screen"

export function InstallCard() {
  if (!useInstall()) return null
  return <Card title={TITLE}><Steps />{offer && <button type="button" class="tonal" onClick={install}>Install</button>}</Card>
}

// Asks once. After that the card in Settings is still there
const SEEN = "install-asked"
export function InstallPopup() {
  const can = useInstall()
  const [seen, setSeen] = useState(() => { try { return !!localStorage.getItem(SEEN) } catch { return false } })
  if (!can || seen) return null
  const close = () => {
    try { localStorage.setItem(SEEN, "1") } catch { /* It asks again next time */ }
    setSeen(true)
  }
  return <Confirm title={TITLE} yes={offer && "Install"} no={offer ? "Not now" : "Got it"} onYes={install} onClose={close}><Steps /></Confirm>
}
