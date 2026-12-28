import { useEffect, useState } from "preact/hooks"
import { Card, Note } from "./ui.jsx"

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

export function InstallCard({ first }) {
  const [, again] = useState(0)
  useEffect(() => {
    const f = () => again((x) => x + 1)
    listeners.add(f)
    return () => listeners.delete(f)
  }, [])
  if (installed() || (!offer && !isApple)) return null
  return (
    <Card title="Put it on your home screen">
      <p>It opens like an app and works without internet.</p>
      {offer ? <button type="button" class="tonal" onClick={() => { offer.prompt(); offer = null; again((x) => x + 1) }}>Install</button>
        : <>
          <p>Open the browser menu, tap Share, then Add to Home Screen.</p>
          <Note>{first ? "Do this first. The home screen app keeps its own data, so answers typed here do not move over."
            : "The home screen app keeps its own data. Save a copy first, then open that copy in the new app."}</Note>
          <Note>Safari can delete data from sites you do not open for a week. The home screen app does not have that problem.</Note>
        </>}
    </Card>
  )
}
