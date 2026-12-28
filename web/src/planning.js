let worker, nextId = 0
const waiting = new Map()

function start() {
  worker = new Worker(new URL("./worker.js", import.meta.url), { type: "module" })
  worker.onmessage = ({ data: { id, result, failed } }) => {
    const call = waiting.get(id)
    waiting.delete(id)
    if (failed) call?.reject(new Error("planning failed"))
    else call?.resolve(result)
  }
  worker.onerror = () => {
    for (const call of waiting.values()) call.reject(new Error("planning failed"))
    waiting.clear()
    worker = null
  }
}
export function runJob(job, prices, input) {
  if (!worker) start()
  return new Promise((resolve, reject) => {
    waiting.set(++nextId, { resolve, reject })
    worker.postMessage({ id: nextId, job, prices, input })
  })
}
export const freshSeed = () => crypto.getRandomValues(new BigUint64Array(1))[0]
