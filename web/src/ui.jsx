import { createContext } from "preact"
import { useContext, useEffect, useId, useRef } from "preact/hooks"
import { back, nav } from "./router.js"

// Holds state, today, change and data for every screen
export const App = createContext()
export const useApp = () => useContext(App)

const ICONS = {
  back: "M19 12H5m6-6-6 6 6 6", next: "m9 6 6 6-6 6", up: "M12 19V5m-6 6 6-6 6 6", plus: "M12 6v12M6 12h12", minus: "M6 12h12",
  today: "M12 8a4 4 0 1 0 0 8 4 4 0 0 0 0-8ZM12 2v2m0 16v2M2 12h2m16 0h2M5 5l1.4 1.4m11.2 11.2L19 19M5 19l1.4-1.4M17.6 6.4 19 5",
  plan: "M5 5h14a1 1 0 0 1 1 1v13a1 1 0 0 1-1 1H5a1 1 0 0 1-1-1V6a1 1 0 0 1 1-1ZM4 10h16M8 3v4m8-4v4",
  grocery: "M3 4h2l2.4 11h10.2L20 7H6M9 20a1 1 0 1 0 0-.01M17 20a1 1 0 1 0 0-.01", progress: "M4 4v16h16M7 15l4-5 3 3 5-7",
  targets: "M12 3a9 9 0 1 0 0 18 9 9 0 0 0 0-18Zm0 5a4 4 0 1 0 0 8 4 4 0 0 0 0-8Zm0 4v.01",
  settings: "M4 7h9m5 0h2M4 17h2m5 0h9M15.5 4.5a2.5 2.5 0 1 0 0 5 2.5 2.5 0 0 0 0-5Zm-7 10a2.5 2.5 0 1 0 0 5 2.5 2.5 0 0 0 0-5Z",
  edit: "m5 19 1-4L16.5 4.5l3 3L9 18l-4 1Z", trash: "M5 7h14M9 7V4h6v3m2 0-1 13H8L7 7m3.5 4v5m3-5v5", ask: "M12 3l2 6.5 6.5 2.5-6.5 2.5L12 21l-2-6.5L3.5 12 10 9.5 12 3Z",
  lock: "M6 11h12v9H6zM8.5 11V7.5a3.5 3.5 0 0 1 7 0V11", timer: "M12 6a7.5 7.5 0 1 0 0 15 7.5 7.5 0 0 0 0-15Zm0 3.5V14M9.5 2.5h5",
  heart: "M12 20S4 15 4 9.2A4.2 4.2 0 0 1 12 7a4.2 4.2 0 0 1 8 2.2C20 15 12 20 12 20Z",
}
export const Icon = ({ name }) => <svg class="icon" viewBox="0 0 24 24" aria-hidden="true"><path d={ICONS[name]} /></svg>

export const Card = ({ children, title, ...rest }) => <section class="card" {...rest}>{title && <h2>{title}</h2>}{children}</section>
export const Note = ({ children, ...rest }) => <p class="note" {...rest}>{children}</p>

// Every screen body goes in this. After a page change the title gets the focus, so screen readers say where they are
export function Page({ title, children }) {
  const heading = useRef()
  useEffect(() => {
    document.title = `${title} | Bowl n Body`
    scrollTo(0, nav.scroll ?? 0)
    if (nav.moved) heading.current.focus({ preventScroll: true })
  }, [])
  return <main class="page"><h1 tabIndex="-1" ref={heading}>{title}</h1>{children}</main>
}

export const SubBar = ({ fallback }) => (
  <header class="top"><div class="bar"><button class="plain" onClick={() => back(fallback)}><Icon name="back" />Back</button></div></header>
)

export function Field({ label, unit, value, onInput, type = "text", mode = "decimal", ...rest }) {
  const id = useId()
  return (
    <div class="field">
      <label for={id}>{label}{unit && <span class="hidden">, {unit}</span>}</label>
      <div class="box">
        <input id={id} type={type} inputMode={mode} autoComplete="off" value={value} onInput={(e) => onInput(e.currentTarget.value)} {...rest} />
        {unit && <span aria-hidden="true">{unit}</span>}
      </div>
    </div>
  )
}

// One row of a radio or checkbox list
export const Choice = ({ title, detail, checked, onChange, name, id }) => (
  <label class="choice">
    <input type={name ? "radio" : "checkbox"} name={name} checked={checked} onChange={onChange} data-id={id} />
    <span><span>{title}</span>{detail && <span class="note">{detail}</span>}</span>
  </label>
)
// Pick one from a list of [value, title, detail]
export function Radios({ legend, note, options, value, onPick, hideLegend }) {
  const name = useId()
  return (
    <fieldset class="choices">
      <legend class={hideLegend ? "hidden" : ""}>{legend}</legend>
      {note && <Note>{note}</Note>}
      {options.map(([v, title, detail]) => <Choice key={v} name={name} title={title} detail={detail} checked={value === v} onChange={() => onPick(v)} id={v} />)}
    </fieldset>
  )
}
export const Checks = ({ legend, note, options, value, onChange }) => (
  <fieldset class="choices">
    <legend>{legend}</legend>
    {note && <Note>{note}</Note>}
    {Object.entries(options).map(([v, title]) => (
      <Choice key={v} title={title} checked={value.includes(v)} onChange={() => onChange(value.includes(v) ? value.filter((x) => x !== v) : [...value, v])} id={v} />
    ))}
  </fieldset>
)
export function Pair({ legend, hideLegend, options, value, onPick, children }) {
  const name = useId()
  return (
    <fieldset class="rows">
      <legend class={hideLegend ? "hidden" : ""}>{legend}</legend>
      {children}
      <div class="pair">{options.map(([v, title]) => (
        <label key={title}><input type="radio" name={name} checked={value === v} onChange={() => onPick(v)} />{title}</label>
      ))}</div>
    </fieldset>
  )
}
export const Stepper = ({ label, name, value, min, max, step = 1, onChange }) => (
  <div class="stepper" role="group" aria-label={name}>
    <span aria-live="polite">{label}</span>
    <div>
      <button type="button" class="round" aria-label={`Less, ${name}`} disabled={value <= min} onClick={() => onChange(Math.max(min, value - step))}><Icon name="minus" /></button>
      <button type="button" class="round" aria-label={`More, ${name}`} disabled={value >= max} onClick={() => onChange(Math.min(max, value + step))}><Icon name="plus" /></button>
    </div>
  </div>
)

export function Confirm({ title, text, children, yes, no = "Cancel", danger, onYes, onClose }) {
  const box = useRef(), id = useId()
  useEffect(() => { box.current.showModal() }, [])
  return (
    <dialog ref={box} aria-labelledby={id} onClose={onClose}>
      <div>
        <h2 id={id}>{title}</h2>
        {text && <p>{text}</p>}
        {children}
        {yes && <button class={danger ? "tonal danger" : "filled"} onClick={() => { box.current.close(); onYes() }}>{yes}</button>}
        <button class="plain center danger" style="color: inherit" onClick={() => box.current.close()}>{no}</button>
      </div>
    </dialog>
  )
}

export const Row = ({ name, children, id }) => <div class="row" data-id={id}><dt>{name}</dt><dd>{children}</dd></div>

// Uses the share sheet on phones and a plain download elsewhere
export async function giveFile(blob, name) {
  const file = new File([blob], name, { type: blob.type })
  if (matchMedia("(pointer: coarse)").matches && navigator.canShare?.({ files: [file] })) {
    try { return await navigator.share({ files: [file] }) } catch (e) { if (e.name === "AbortError") return }
  }
  const link = document.createElement("a")
  link.href = URL.createObjectURL(file)
  link.download = name
  link.click()
  setTimeout(() => URL.revokeObjectURL(link.href), 60000)
}
