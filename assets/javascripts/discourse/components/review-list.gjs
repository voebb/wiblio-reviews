import Component from "@glimmer/component";
import { tracked } from "@glimmer/tracking";
import { fn } from "@ember/helper";
import { on } from "@ember/modifier";
import { action } from "@ember/object";
import { service } from "@ember/service";
import { ajax } from "discourse/lib/ajax";
import { eq } from "discourse/truth-helpers";
import DButton from "discourse/ui-kit/d-button";
import { i18n } from "discourse-i18n";
import { reportsPath, reviewError, saveReview } from "../lib/review-api.js";

function stamp(date) {
  return new Date(date).toLocaleString(document.documentElement.lang || "de", {
    dateStyle: "medium",
    timeStyle: "short",
  });
}

function describe(item) {
  return {
    ...item,
    date: stamp(item.created_at || item.changed_at),
    state: i18n("wiblio_reviews.state." + item.status),
  };
}

export default class ReviewList extends Component {
  @service currentUser;

  @tracked busy = false;
  @tracked detail;
  @tracked error;
  @tracked filter = "";
  @tracked next;
  @tracked reason = "";
  @tracked rows = [];
  @tracked zoom = false;

  filters = ["", "open", "in_progress", "ready", "done"].map((key) => ({
    key,
    label: "wiblio_reviews.state." + (key || "all"),
  }));

  constructor() {
    super(...arguments);
    this.load();
  }

  get transitions() {
    return this.detail.actions.map((state) => ({
      state,
      label:
        "wiblio_reviews.action." +
        (this.detail.status === "ready" && state === "in_progress"
          ? "return"
          : state),
      disabled:
        this.busy ||
        (!this.reason.trim() &&
          (state === "ready" ||
            this.detail.status === "done" ||
            (state === "in_progress" && this.detail.status === "ready"))),
    }));
  }

  @action
  async load(status = "", before = 0) {
    if (this.busy) {
      return;
    }
    this.busy = true;
    this.error = null;
    this.detail = null;
    this.filter = status;
    if (!before) {
      this.rows = [];
      this.next = null;
    }
    try {
      const result = await ajax(reportsPath + ".json", {
        data: { status, before },
      });
      this.rows = [...this.rows, ...result.reviews.map(describe)];
      this.next = result.next;
    } catch (error) {
      this.error = reviewError(error);
    } finally {
      this.busy = false;
    }
  }

  @action
  async open(id) {
    this.busy = true;
    this.error = null;
    try {
      this.#show(await ajax(reportsPath + "/" + id + ".json"));
    } catch (error) {
      this.error = reviewError(error);
    } finally {
      this.busy = false;
    }
  }

  @action
  toggleZoom() {
    this.zoom = !this.zoom;
  }

  @action
  edit(event) {
    this.reason = event.target.value;
  }

  @action
  async change(status) {
    this.busy = true;
    this.error = null;
    try {
      const item = await saveReview(
        {
          revision: this.detail.status_revision,
          status,
          reason: this.reason.trim(),
        },
        this.detail.id
      );
      this.#show({ ...item, png: this.detail.png });
    } catch (error) {
      this.error = reviewError(error);
    } finally {
      this.busy = false;
    }
  }

  #show(item) {
    this.detail = {
      ...describe(item),
      src: "data:image/png;base64," + item.png,
      latest: item.history.length ? describe(item.history[0]) : null,
      history: item.history.slice(1).map(describe),
    };
    this.reason = "";
    this.zoom = false;
  }

  <template>
    {{#if this.error}}<p
        class="alert alert-error"
        role="alert"
      >{{this.error}}</p>{{/if}}
    {{#if this.detail}}
      <div class="wiblio-reviews__tools">
        <DButton
          class="btn-flat"
          @action={{fn this.load this.filter 0}}
          @disabled={{this.busy}}
          @icon="arrow-left"
          @label="wiblio_reviews.list"
        />
        <span
          class="wiblio-reviews__state"
          data-state={{this.detail.status}}
        >{{this.detail.state}}</span>
      </div>
      <p class="wiblio-reviews__meta"><strong>#{{this.detail.id}}
          ·
          {{this.detail.reporter}}</strong>
        ·
        {{this.detail.date}}</p>
      <p class="wiblio-reviews__text">{{this.detail.comment}}</p>
      <div class="wiblio-reviews__preview">
        <button
          aria-label={{i18n "wiblio_reviews.zoom"}}
          aria-pressed={{this.zoom}}
          class={{if this.zoom "is-zoomed"}}
          type="button"
          {{on "click" this.toggleZoom}}
        >
          <img alt={{i18n "wiblio_reviews.image"}} src={{this.detail.src}} />
        </button>
      </div>
      {{#let this.detail.context as |ctx|}}
        <small>{{ctx.page}}
          ·
          {{ctx.width}}
          ×
          {{ctx.height}}
          ·
          {{i18n "wiblio_reviews.screen"}}
          {{ctx.screen_width}}
          ×
          {{ctx.screen_height}}
          ·
          {{i18n "wiblio_reviews.theme"}}
          {{ctx.theme}}
          ·
          <code title={{ctx.build}}>{{ctx.version}}</code></small>
      {{/let}}
      {{#if this.detail.latest}}
        {{#let this.detail.latest as |latest|}}
          <div class="wiblio-reviews__latest">
            <strong>{{latest.state}}</strong>
            ·
            {{latest.actor}}
            ·
            {{latest.date}}
            {{#if latest.reason}}<p
                class="wiblio-reviews__text"
              >{{latest.reason}}</p>{{/if}}
            {{#if latest.commit_refs}}<code>{{latest.commit_refs}}</code>{{/if}}
          </div>
        {{/let}}
      {{/if}}
      {{#if this.detail.actions.length}}
        <label class="wiblio-reviews__description">
          {{i18n "wiblio_reviews.note"}}
          <textarea
            disabled={{this.busy}}
            maxlength="1000"
            placeholder={{i18n "wiblio_reviews.note_hint"}}
            rows="2"
            value={{this.reason}}
            {{on "input" this.edit}}
          ></textarea>
        </label>
        <div class="wiblio-reviews__tools">
          {{#each this.transitions as |choice index|}}
            <DButton
              class={{if index "btn-default" "btn-primary"}}
              @action={{fn this.change choice.state}}
              @disabled={{choice.disabled}}
              @label={{choice.label}}
            />
          {{/each}}
        </div>
      {{/if}}
      {{#each this.detail.history as |step|}}
        <div class="wiblio-reviews__step">
          <strong>{{step.state}}</strong>
          ·
          {{step.actor}}
          ·
          {{step.date}}
          {{#if step.reason}}<p
              class="wiblio-reviews__text"
            >{{step.reason}}</p>{{/if}}
          {{#if step.commit_refs}}<code>{{step.commit_refs}}</code>{{/if}}
        </div>
      {{/each}}
    {{else}}
      <p class="wiblio-reviews__hint">{{i18n
          (if
            this.currentUser.admin
            "wiblio_reviews.all_reports"
            "wiblio_reviews.mine"
          )
        }}</p>
      <div class="wiblio-reviews__tools">
        {{#each this.filters as |filter|}}
          <DButton
            class="btn-small"
            @action={{fn this.load filter.key 0}}
            @ariaPressed={{eq filter.key this.filter}}
            @disabled={{this.busy}}
            @label={{filter.label}}
          />
        {{/each}}
      </div>
      {{#each this.rows as |row|}}
        <button
          class="wiblio-reviews__row"
          disabled={{this.busy}}
          type="button"
          {{on "click" (fn this.open row.id)}}
        >
          <span class="wiblio-reviews__summary">{{row.comment}}</span>
          <span
            class="wiblio-reviews__state"
            data-state={{row.status}}
          >{{row.state}}</span>
          <small>#{{row.id}} · {{row.reporter}} · {{row.date}} </small>
        </button>
      {{else}}
        {{#unless this.busy}}<p>{{i18n "wiblio_reviews.empty"}}</p>{{/unless}}
      {{/each}}
      {{#if this.next}}
        <DButton
          class="btn-default"
          @action={{fn this.load this.filter this.next}}
          @disabled={{this.busy}}
          @label="wiblio_reviews.more"
        />
      {{/if}}
    {{/if}}
    {{#if this.busy}}<p role="status">{{i18n "loading"}}</p>{{/if}}
  </template>
}
