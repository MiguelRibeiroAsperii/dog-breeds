import { api, LightningElement } from "lwc";
import { formatLabel, LABELS } from "c/dogBreedLabels";

// It knows nothing about the Dog API: it only shows the page it is told about and reports the page the user asked for.
export default class DogBreedPagination extends LightningElement {
  @api currentPage = 1;
  @api lastPage = 1;
  // The buttons and the field stay disabled while the parent loads, so requests cannot pile up
  @api isLoading = false;

  labels = LABELS;

  errorMessage = "";

  // The page and the loading state the field was last put in line with; see renderedCallback
  syncedPage;
  wasLoading = false;

  // Only when the page changed or a request ended: after a failed request the page did not change, so this is what
  // removes the number that was typed. Any other render leaves alone what the user is typing.
  renderedCallback() {
    const input = this.refs.pageInput;
    const requestEnded = this.wasLoading && !this.isLoading;
    this.wasLoading = this.isLoading;
    if (input && (requestEnded || this.syncedPage !== this.currentPage)) {
      input.value = this.currentPage;
      this.syncedPage = this.currentPage;
    }
  }

  get ofLastPageText() {
    return formatLabel(LABELS.ofLastPage, this.lastPage);
  }

  get isPreviousDisabled() {
    return this.isLoading || this.currentPage <= 1;
  }

  get isNextDisabled() {
    return this.isLoading || this.currentPage >= this.lastPage;
  }

  handlePrevious() {
    this.goToPage(this.currentPage - 1);
  }

  handleNext() {
    this.goToPage(this.currentPage + 1);
  }

  handlePageKeyUp(event) {
    // Typing "21" must not load page 2 on the way to page 21
    if (event.key !== "Enter") {
      this.errorMessage = "";
      return;
    }

    const page = Number(event.target.value);
    // An empty field gives 0, so it fails this check together with 0, negative numbers, decimals and pages past the end
    if (!Number.isInteger(page) || page < 1 || page > this.lastPage) {
      this.errorMessage = formatLabel(LABELS.invalidPage, this.lastPage);
      return;
    }

    this.errorMessage = "";
    if (page !== this.currentPage) {
      this.goToPage(page);
    }
  }

  // What was typed and not confirmed with Enter is dropped, so the field always shows the page really on screen
  handlePageBlur(event) {
    this.errorMessage = "";
    event.target.value = this.currentPage;
  }

  goToPage(page) {
    this.dispatchEvent(new CustomEvent("gotopage", { detail: page }));
  }
}
