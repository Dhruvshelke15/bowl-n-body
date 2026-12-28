import { useEffect, useState } from "preact/hooks"
import * as Day from "./day.js"
import { back } from "./router.js"
import { addPhoto, deletePhoto, photos } from "./store.js"
import { Card, Confirm, giveFile, Note, Page, useApp } from "./ui.jsx"

const long = (key) => Day.format(key, { day: "numeric", month: "long", year: "numeric" })

// Drawing the photo again makes it smaller and drops its location and other hidden details
async function shrink(file) {
  const image = await createImageBitmap(file, { imageOrientation: "from-image" })
  const scale = Math.min(1, 1600 / Math.max(image.width, image.height))
  const canvas = Object.assign(document.createElement("canvas"), { width: Math.round(image.width * scale), height: Math.round(image.height * scale) })
  canvas.getContext("2d").drawImage(image, 0, 0, canvas.width, canvas.height)
  image.close()
  return new Promise((resolve, reject) => canvas.toBlob((blob) => (blob ? resolve(blob) : reject(new Error("no photo"))), "image/jpeg", 0.85))
}

// Saved as plain bytes, because Safari can refuse to store files in a private window
const toBlob = (photo) => new Blob([photo.bytes], { type: "image/jpeg" })

function Picture({ photo, ...rest }) {
  const [url, setUrl] = useState()
  useEffect(() => {
    const made = URL.createObjectURL(toBlob(photo))
    setUrl(made)
    return () => URL.revokeObjectURL(made)
  }, [photo.id])
  return <img src={url} {...rest} />
}

export function PhotosCard() {
  const { today } = useApp()
  const [all, setAll] = useState([])
  const [failed, setFailed] = useState(false)
  const read = () => photos().then(setAll, () => setFailed(true))
  useEffect(() => { read() }, [])
  async function add(event) {
    const input = event.currentTarget, file = input.files[0]
    if (!file) return
    setFailed(false)
    try { await addPhoto({ date: today, bytes: await (await shrink(file)).arrayBuffer() }); await read() } catch { setFailed(true) }
    input.value = ""
  }
  return (
    <Card title="Photos">
      <Note>Take one every 2 to 4 weeks if you like. Photos you add here stay on this device.</Note>
      {all.length > 0 && <ul class="photos">{all.map((p) => <li key={p.id}><a href={`#/photo/${p.id}`}><Picture photo={p} alt={`Photo from ${long(p.date)}`} /></a></li>)}</ul>}
      <label class="tonal" style="position: relative">Add a photo<input type="file" accept="image/*" onChange={add} style="position: absolute; inset: 0; width: 100%; opacity: 0" /></label>
      {failed && <p role="alert" class="problem">The photo could not be saved. Try again.</p>}
    </Card>
  )
}

export function Photo({ id }) {
  const [photo, setPhoto] = useState()
  const [asking, setAsking] = useState(false)
  const [failed, setFailed] = useState(false)
  useEffect(() => { photos().then((all) => setPhoto(all.find((p) => p.id === id) ?? null), () => setPhoto(null)) }, [id])
  if (photo === undefined) return null
  if (!photo) return <Page title="Photo"><p>This photo could not be opened.</p></Page>
  return (
    <Page title={long(photo.date)}>
      <Picture class="photo" photo={photo} alt="Progress photo" />
      <button class="tonal" onClick={() => giveFile(toBlob(photo), `photo-${photo.date}.jpg`)}>Save or share</button>
      <button class="tonal" onClick={() => setAsking(true)}>Delete photo</button>
      {failed && <p role="alert" class="problem">The photo could not be deleted. Try again.</p>}
      {asking && <Confirm title="Delete this photo?" yes="Delete photo" danger onClose={() => setAsking(false)}
        onYes={() => deletePhoto(id).then(() => back("progress"), () => setFailed(true))} />}
    </Page>
  )
}
