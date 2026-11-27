export const SignaturePad = {
  mounted() {
    const canvas = this.el.querySelector("canvas")
    const input = this.el.querySelector("input[type=hidden]")
    const ctx = canvas.getContext("2d")
    ctx.strokeStyle = "#172033"
    ctx.lineWidth = 5
    ctx.lineCap = "round"
    ctx.lineJoin = "round"
    let pointer = null
    let hasInk = false
    const point = event => {
      const bounds = canvas.getBoundingClientRect()
      return [(event.clientX - bounds.left) * canvas.width / bounds.width,
        (event.clientY - bounds.top) * canvas.height / bounds.height]
    }
    canvas.addEventListener("pointerdown", event => {
      if (pointer !== null || event.button !== 0) return
      event.preventDefault()
      pointer = event.pointerId
      canvas.setPointerCapture(pointer)
      ctx.beginPath()
      ctx.moveTo(...point(event))
    })
    canvas.addEventListener("pointermove", event => {
      if (event.pointerId !== pointer) return
      ctx.lineTo(...point(event))
      ctx.stroke()
      ctx.beginPath()
      ctx.moveTo(...point(event))
      hasInk = true
    })
    const finish = event => {
      if (event.pointerId !== pointer) return
      pointer = null
      if (hasInk) input.value = canvas.toDataURL("image/png")
    }
    canvas.addEventListener("pointerup", finish)
    canvas.addEventListener("pointercancel", finish)
    canvas.addEventListener("lostpointercapture", finish)
    this.el.querySelector("button").addEventListener("click", () => {
      ctx.clearRect(0, 0, canvas.width, canvas.height)
      input.value = ""
      hasInk = false
    })
  }
}
