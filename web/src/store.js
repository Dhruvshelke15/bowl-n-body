// Everything stays in this browser. One object for the answers and plans, and a second store for photos
const NAME = "bowl-n-body"
const channel = typeof BroadcastChannel === "undefined" ? null : new BroadcastChannel(NAME)
let opening

function open() {
  opening ??= new Promise((resolve, reject) => {
    const request = indexedDB.open(NAME, 1)
    request.onupgradeneeded = () => {
      request.result.createObjectStore("app")
      request.result.createObjectStore("photos", { keyPath: "id", autoIncrement: true })
    }
    request.onsuccess = () => {
      // iOS can drop the connection while the app is in the background, so open it again when needed
      request.result.onclose = () => { opening = undefined }
      resolve(request.result)
    }
    request.onerror = () => { opening = undefined; reject(request.error) }
  })
  return opening
}

async function run(stores, mode, work) {
  let db = await open()
  let tx
  try { tx = db.transaction(stores, mode) } catch {
    opening = undefined
    db = await open()
    tx = db.transaction(stores, mode)
  }
  return new Promise((resolve, reject) => {
    let result
    tx.oncomplete = () => resolve(result)
    tx.onabort = tx.onerror = () => reject(tx.error ?? new Error("not saved"))
    work(tx, (value) => { result = value })
  })
}

export const empty = () => ({ version: 1, profile: null, weights: [], waists: [], days: [], checks: [], groceries: [], prices: [], units: null })

export const load = () => run(["app"], "readonly", (tx, done) => {
  const request = tx.objectStore("app").get("state")
  request.onsuccess = () => done(request.result ?? empty())
})

// Reads, edits and writes in one step, so two open tabs can not undo each other. A failure changes nothing
export async function change(edit) {
  const next = await run(["app"], "readwrite", (tx, done) => {
    const app = tx.objectStore("app"), request = app.get("state")
    request.onsuccess = () => {
      try {
        const state = request.result ?? empty()
        edit(state)
        app.put(state, "state")
        done(state)
      } catch { tx.abort() }
    }
  })
  channel?.postMessage("changed")
  return next
}

export async function eraseAll() {
  await run(["app", "photos"], "readwrite", (tx) => {
    tx.objectStore("app").clear()
    tx.objectStore("photos").clear()
  })
  channel?.postMessage("changed")
}

export const photos = () => run(["photos"], "readonly", (tx, done) => {
  const request = tx.objectStore("photos").getAll()
  request.onsuccess = () => done(request.result.sort((a, b) => b.date - a.date || b.id - a.id))
})
export const addPhoto = (photo) => run(["photos"], "readwrite", (tx) => { tx.objectStore("photos").add(photo) })
export const deletePhoto = (id) => run(["photos"], "readwrite", (tx) => { tx.objectStore("photos").delete(id) })

// Another tab saved something
export function onOtherTab(call) {
  channel?.addEventListener("message", call)
  return () => channel?.removeEventListener("message", call)
}
