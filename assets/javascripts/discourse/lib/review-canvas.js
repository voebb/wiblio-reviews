export default class ReviewCanvas {
  #base = document.createElement("canvas");
  #marks = [];
  #start;
  #surface;

  constructor(canvas, image) {
    this.#surface = canvas;
    const scale = Math.min(1, 2048 / Math.max(image.width, image.height));
    this.#base.width = canvas.width = Math.max(
      1,
      Math.round(image.width * scale)
    );
    this.#base.height = canvas.height = Math.max(
      1,
      Math.round(image.height * scale)
    );
    const context = this.#base.getContext("2d");
    context.fillStyle = "white";
    context.fillRect(0, 0, canvas.width, canvas.height);
    context.drawImage(image, 0, 0, canvas.width, canvas.height);
    this.#paint();
  }

  start(event, redact) {
    if (!event.isPrimary || event.button !== 0) {
      return;
    }
    this.#surface.setPointerCapture(event.pointerId);
    this.#start = { ...this.#point(event), redact, pointer: event.pointerId };
  }

  move(event, finish = false) {
    if (this.#start?.pointer !== event.pointerId) {
      return;
    }
    const a = this.#start;
    const b = this.#point(event);
    const x = Math.floor(Math.min(a.x, b.x));
    const y = Math.floor(Math.min(a.y, b.y));
    const mark = {
      x,
      y,
      width: Math.ceil(Math.max(a.x, b.x)) - x,
      height: Math.ceil(Math.max(a.y, b.y)) - y,
      redact: a.redact,
    };
    if (finish) {
      if (mark.width > 1 && mark.height > 1) {
        this.#marks.push(mark);
      }
      this.cancel();
    } else {
      this.#paint(mark);
    }
  }

  cancel() {
    this.#start = null;
    this.#paint();
  }

  undo() {
    this.#marks.pop();
    this.cancel();
  }

  encode() {
    if (this.#start) {
      return;
    }
    const canvas = document.createElement("canvas");
    for (const ratio of [1, 0.8, 0.65, 0.5, 0.4]) {
      canvas.width = Math.max(1, Math.round(this.#surface.width * ratio));
      canvas.height = Math.max(1, Math.round(this.#surface.height * ratio));
      canvas
        .getContext("2d")
        .drawImage(this.#surface, 0, 0, canvas.width, canvas.height);
      const data = canvas.toDataURL("image/png").split(",")[1];
      if (data && data.length < 2650000) {
        return data;
      }
    }
  }

  #point(event) {
    const rect = this.#surface.getBoundingClientRect();
    return {
      x: ((event.clientX - rect.left) * this.#surface.width) / rect.width,
      y: ((event.clientY - rect.top) * this.#surface.height) / rect.height,
    };
  }

  #paint(preview) {
    const context = this.#surface.getContext("2d");
    context.drawImage(this.#base, 0, 0);
    for (const mark of preview ? [...this.#marks, preview] : this.#marks) {
      const { x, y, width, height, redact } = mark;
      if (redact) {
        context.fillStyle = "#101014";
        context.fillRect(x, y, width, height);
      } else {
        const weight = Math.max(2, this.#surface.width / 420);
        context.lineWidth = weight + 2;
        context.strokeStyle = "#fff";
        context.strokeRect(x, y, width, height);
        context.lineWidth = weight;
        context.strokeStyle = "#db2046";
        context.strokeRect(x, y, width, height);
      }
    }
  }
}
