import Component from "@glimmer/component";
import { action } from "@ember/object";
import { service } from "@ember/service";
import { apiInitializer } from "discourse/lib/api";
import DButton from "discourse/ui-kit/d-button";
import ReviewModal from "../components/review-modal.gjs";

class ReviewButton extends Component {
  @service modal;
  @service router;

  @action
  open() {
    this.modal.show(ReviewModal, {
      model: {
        page: this.router.currentRouteName || "unknown",
        width: window.innerWidth,
        height: window.innerHeight,
        screen_width: window.screen.width || window.innerWidth,
        screen_height: window.screen.height || window.innerHeight,
        theme: Number(
          document.querySelector('meta[name="discourse_theme_id"]')?.content ||
            0
        ),
      },
    });
  }

  <template>
    <li class="wiblio-review-button">
      <DButton
        class="btn-flat icon"
        @action={{this.open}}
        @ariaLabel="wiblio_reviews.report"
        @icon="bug"
        @label="wiblio_reviews.report"
        @title="wiblio_reviews.report"
      />
    </li>
  </template>
}

export default apiInitializer((api) => {
  if (
    api.getCurrentUser() &&
    ["dev.enstef.de", "team.enstef.de"].includes(window.location.hostname)
  ) {
    api.headerIcons.add("wiblio-reviews", ReviewButton, { before: "search" });
  }
});
