import { api, LightningElement } from "lwc";
// The texts of the footer, from Custom Labels, and the helper that fills their placeholders
import { formatLabel, LABELS } from "c/dogBreedLabels";

// The footer of the breed table: Previous and Next buttons, and a field to jump to a page.
// It knows nothing about the Dog API: it only shows the page it is told about and reports the page the user asked for.
export default class DogBreedPagination extends LightningElement {
  // The page being shown, counted from 1
  @api currentPage = 1;
  // The number of the last page
  @api lastPage = 1;
  // True while the parent is loading a page; the buttons and the field stay disabled so requests cannot pile up
  @api isLoading = false;

  // The texts the template shows (labels.previous and so on)
  labels = LABELS;

  // The complaint shown under the row when the typed page is not valid; empty when there is nothing to report
  errorMessage = "";

  // The page and the loading state the field was last put in line with; see renderedCallback
  syncedPage;
  wasLoading = false;

  // Puts the number field back in line with the page on screen, but only when that page changed or a request ended.
  // After a request that failed the page did not change, so this is what removes the number that was typed. Any
  // other render (the message under the row appearing or going away) leaves alone what the user is typing.
  renderedCallback() {
    const input = this.refs.pageInput;
    const requestEnded = this.wasLoading && !this.isLoading;
    this.wasLoading = this.isLoading;
    if (input && (requestEnded || this.syncedPage !== this.currentPage)) {
      input.value = this.currentPage;
      this.syncedPage = this.currentPage;
    }
  }

  // "of 29": the text after the page number field
  get ofLastPageText() {
    return formatLabel(LABELS.ofLastPage, this.lastPage);
  }

  // Previous makes no sense on the first page
  get isPreviousDisabled() {
    return this.isLoading || this.currentPage <= 1;
  }

  // Next makes no sense on the last page
  get isNextDisabled() {
    return this.isLoading || this.currentPage >= this.lastPage;
  }

  // The user clicked Previous
  handlePrevious() {
    this.goToPage(this.currentPage - 1);
  }

  // The user clicked Next
  handleNext() {
    this.goToPage(this.currentPage + 1);
  }

  // The user pressed a key in the page number field
  handlePageKeyUp(event) {
    // Every key except Enter only edits the number: typing "21" must not load page 2 on the way to page 21.
    // The user is editing again, so an earlier complaint no longer applies.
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
    // Asking for the page already on screen would only repeat the request
    if (page !== this.currentPage) {
      this.goToPage(page);
    }
  }

  // The user left the field: whatever was typed and not confirmed with Enter is dropped, so the field always shows
  // the page that is really on screen
  handlePageBlur(event) {
    this.errorMessage = "";
    event.target.value = this.currentPage;
  }

  // Tells the parent which page the user wants; the parent decides how to load it
  goToPage(page) {
    this.dispatchEvent(new CustomEvent("gotopage", { detail: page }));
  }
}
