// Pages live after the hash, such as #/meal/2-lunch, so the Back button and swipe work everywhere
import { useEffect, useState } from "preact/hooks"

const now = () => location.hash.replace(/^#\/?/, "") || "today"
const stack = [now()]
const scrolls = new Map()
export const nav = { moved: false }
history.scrollRestoration = "manual"
addEventListener("scroll", () => scrolls.set(stack.at(-1), scrollY), { passive: true })

export function useRoute() {
  const [route, setRoute] = useState(now)
  useEffect(() => {
    const change = () => {
      const next = now(), isBack = stack.at(-2) === next
      if (isBack) stack.pop()
      else if (stack.at(-1) !== next) stack.push(next)
      nav.moved = true
      nav.scroll = isBack ? scrolls.get(next) ?? 0 : 0
      setRoute(next)
    }
    addEventListener("hashchange", change)
    // The address may have changed before this ran
    if (now() !== stack.at(-1)) change()
    return () => removeEventListener("hashchange", change)
  }, [])
  return route.split("/")
}
export const go = (path) => { location.hash = `#/${path}` }
export const back = (fallback = "today") => (stack.length > 1 ? history.back() : go(fallback))
