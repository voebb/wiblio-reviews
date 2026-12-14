import { ajax } from "discourse/lib/ajax";
import { i18n } from "discourse-i18n";

export const reportsPath = "/wiblio-reviews/reports";

export function saveReview(data, id) {
  return ajax(reportsPath + (id ? "/" + id : "") + ".json", {
    type: id ? "PATCH" : "POST",
    contentType: "application/json",
    data: JSON.stringify({ review_secret: data }),
  });
}

export function reviewError(error) {
  const keys = { 409: "conflict", 422: "invalid", 429: "limit", 507: "full" };
  return i18n("wiblio_reviews." + (keys[error?.jqXHR?.status] || "error"));
}
