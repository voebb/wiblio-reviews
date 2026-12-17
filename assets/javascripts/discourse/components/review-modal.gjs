import Component from "@glimmer/component";
import { tracked } from "@glimmer/tracking";
import { fn } from "@ember/helper";
import { on } from "@ember/modifier";
import { action } from "@ember/object";
import didInsert from "@ember/render-modifiers/modifiers/did-insert";
import { not } from "discourse/truth-helpers";
import DButton from "discourse/ui-kit/d-button";
import DModal from "discourse/ui-kit/d-modal";
import { i18n } from "discourse-i18n";
import { reviewError, saveReview } from "../lib/review-api.js";
import ReviewCanvas from "../lib/review-canvas.js";
import ReviewList from "./review-list.gjs";

export default class ReviewModal extends Component {
  @tracked busy = false;
  @tracked comment = "";
  @tracked editor;
  @tracked error;
  @tracked list = false;
  @tracked redact = false;
  @tracked sent;

  #canvas;
  #requestId;

  constructor() {
    super(...arguments);
    document.addEventListener("paste", this.paste, true);
  }

  willDestroy() {
    document.removeEventListener("paste", this.paste, true);
    super.willDestroy(...arguments);
  }

  get disabled() {
    return this.busy || !this.editor || !this.comment.trim();
  }

  @action
  register(canvas) {
    this.#canvas = canvas;
  }

  @action
  paste(event) {
    const file = event.clipboardData?.files[0];
    if (!this.list && file) {
      event.preventDefault();
      event.stopPropagation();
      this.#load(file);
    }
  }

  @action
  choose(event) {
    this.#load(event.target.files[0]);
    event.target.value = "";
  }

  @action
  drag(event) {
    event.preventDefault();
    event.stopPropagation();
  }

  @action
  drop(event) {
    this.drag(event);
    this.#load(event.dataTransfer.files[0]);
  }

  @action
  start(event) {
    if (!this.busy) {
      this.editor.start(event, this.redact);
    }
  }

  @action
  move(event) {
    this.editor.move(event);
  }

  @action
  finish(event) {
    this.editor.move(event, true);
  }

  @action
  cancel() {
    this.editor.cancel();
  }

  @action
  undo() {
    this.editor.undo();
  }

  @action
  tool(redact) {
    this.redact = redact;
  }

  @action
  describe(event) {
    this.comment = event.target.value;
  }

  @action
  tab(list) {
    this.list = list;
    this.sent = null;
  }

  @action
  async submit() {
    if (this.disabled) {
      return;
    }
    this.busy = true;
    this.error = null;
    try {
      const png = this.editor.encode();
      if (!png) {
        this.error = i18n("wiblio_reviews.file_error");
        return;
      }
      const result = await saveReview({
        ...this.args.model,
        comment: this.comment.trim(),
        request_id: this.#requestId,
        png,
      });
      this.comment = "";
      this.#canvas.width = 1;
      this.editor = null;
      this.list = true;
      this.sent = result.id;
    } catch (error) {
      this.error = reviewError(error);
    } finally {
      this.busy = false;
    }
  }

  async #load(file) {
    if (!file || this.busy) {
      return;
    }
    this.busy = true;
    this.error = null;
    let image;
    try {
      if (
        file.size > 16 * 1024 ** 2 ||
        !["image/png", "image/jpeg", "image/webp"].includes(file.type)
      ) {
        throw new Error();
      }
      image = await createImageBitmap(file);
      if (image.width * image.height > 40000000) {
        throw new Error();
      }
      if (!this.isDestroying) {
        this.editor = new ReviewCanvas(this.#canvas, image);
        this.#requestId = crypto.randomUUID();
        this.redact = false;
      }
    } catch {
      this.error = i18n("wiblio_reviews.file_error");
    } finally {
      image?.close();
      this.busy = false;
    }
  }

  <template>
    <DModal
      class="wiblio-reviews"
      @closeModal={{@closeModal}}
      @title={{i18n "wiblio_reviews.title"}}
    >
      <:body>
        <div class="wiblio-reviews__tabs">
          <DButton
            class="btn-flat"
            @action={{fn this.tab false}}
            @ariaPressed={{not this.list}}
            @disabled={{this.busy}}
            @label="wiblio_reviews.report"
          />
          <DButton
            class="btn-flat"
            @action={{fn this.tab true}}
            @ariaPressed={{this.list}}
            @disabled={{this.busy}}
            @label="wiblio_reviews.list"
          />
        </div>
        <div hidden={{this.list}}>
          <p class="wiblio-reviews__hint">{{i18n "wiblio_reviews.privacy"}}</p>
          <div
            class="wiblio-reviews__drop"
            {{on "dragover" this.drag}}
            {{on "drop" this.drop}}
          >
            {{#if this.editor}}
              <div class="wiblio-reviews__tools">
                <DButton
                  class="btn-small"
                  @action={{fn this.tool false}}
                  @ariaPressed={{not this.redact}}
                  @immediate={{true}}
                  @label="wiblio_reviews.mark"
                />
                <DButton
                  class="btn-small"
                  @action={{fn this.tool true}}
                  @ariaPressed={{this.redact}}
                  @immediate={{true}}
                  @label="wiblio_reviews.redact"
                />
                <DButton
                  class="btn-small btn-flat"
                  @action={{this.undo}}
                  @disabled={{this.busy}}
                  @immediate={{true}}
                  @label="wiblio_reviews.undo"
                />
              </div>
            {{else}}
              <strong>{{i18n "wiblio_reviews.paste"}}</strong>
            {{/if}}
            {{! A rectangle needs a start point. Only pointerup commits it. }}
            {{! eslint-disable ember/template-no-pointer-down-event-binding }}
            <canvas
              aria-label={{i18n "wiblio_reviews.image"}}
              hidden={{not this.editor}}
              {{didInsert this.register}}
              {{on "pointerdown" this.start}}
              {{on "pointermove" this.move}}
              {{on "pointerup" this.finish}}
              {{on "pointercancel" this.cancel}}
            ></canvas>
            {{! eslint-enable ember/template-no-pointer-down-event-binding }}
            <label class="wiblio-reviews__file">
              {{i18n
                (if
                  this.editor "wiblio_reviews.replace" "wiblio_reviews.choose"
                )
              }}
              <input
                accept="image/png,image/jpeg,image/webp"
                disabled={{this.busy}}
                type="file"
                {{on "change" this.choose}}
              />
            </label>
          </div>
          <label class="wiblio-reviews__description">
            {{i18n "wiblio_reviews.describe"}}
            <textarea
              disabled={{this.busy}}
              maxlength="2000"
              placeholder={{i18n "wiblio_reviews.example"}}
              rows="3"
              value={{this.comment}}
              {{on "input" this.describe}}
            ></textarea>
          </label>
          {{#if this.error}}<p
              class="alert alert-error"
              role="alert"
            >{{this.error}}</p>{{/if}}
          <div class="wiblio-reviews__submit">
            <small>{{@model.page}}
              ·
              {{@model.width}}
              ×
              {{@model.height}}
              ·
              {{i18n "wiblio_reviews.theme"}}
              {{@model.theme}}</small>
            <DButton
              class="btn-primary"
              @action={{this.submit}}
              @disabled={{this.disabled}}
              @immediate={{true}}
              @label="wiblio_reviews.send"
            />
          </div>
        </div>
        {{#if this.list}}
          {{#if this.sent}}<p class="alert alert-success" role="status">{{i18n
                "wiblio_reviews.sent"
                id=this.sent
              }}</p>{{/if}}
          <ReviewList />
        {{/if}}
      </:body>
    </DModal>
  </template>
}
