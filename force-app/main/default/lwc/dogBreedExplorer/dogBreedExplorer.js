import { LightningElement } from "lwc";
// The Apex method that returns one page of breeds with the org status of each; called with await, not @wire,
// because the method is not cacheable
import getBreedPage from "@salesforce/apex/DogBreedController.getBreedPage";

// Centers a column: the table applies this to the header and to every cell of the column
const CENTERED = { alignment: "center" };

// The table columns. Every fieldName must match a property of the row objects built in loadPage().
// The header menu is switched off on every column (see the map below): it only adds clutter to this table.
const COLUMNS = [
  // The name is the main identifier: fixed width, wraps if a name is long
  { label: "Breed Name", fieldName: "name", type: "text", initialWidth: 160, wrapText: true },
  // No width: the description takes whatever space the other columns leave. It uses the custom type of dogBreedTable,
  // which wraps the text to 3 lines without splitting words with hyphens
  { label: "Description", fieldName: "description", type: "breedDescription", wrapText: true },
  // Whole years; the number type formats the value, and the column is centered
  {
    label: "Avg lifespan (yrs)",
    fieldName: "averageLifespan",
    type: "number",
    initialWidth: 125,
    cellAttributes: CENTERED,
    typeAttributes: { maximumFractionDigits: 0 }
  },
  // Weights always show one decimal, as they are stored; 170 px is the width the full header needs
  {
    label: "Male avg weight (kg)",
    fieldName: "maleAverageWeight",
    type: "number",
    initialWidth: 170,
    cellAttributes: CENTERED,
    typeAttributes: { minimumFractionDigits: 1, maximumFractionDigits: 1 }
  },
  // Same as above; the longer label needs 185 px
  {
    label: "Female avg weight (kg)",
    fieldName: "femaleAverageWeight",
    type: "number",
    initialWidth: 185,
    cellAttributes: CENTERED,
    typeAttributes: { minimumFractionDigits: 1, maximumFractionDigits: 1 }
  },
  // The boolean type draws a check mark for true and nothing for false; centered under its header
  {
    label: "Hypoallergenic",
    fieldName: "hypoallergenic",
    type: "boolean",
    initialWidth: 130,
    cellAttributes: CENTERED
  },
  { label: "Origin", fieldName: "originCountry", type: "text", initialWidth: 110 },
  // Whether the breed already exists as a record in the org (calculated in loadPage); centered like the other tick box
  { label: "In org", fieldName: "inOrg", type: "boolean", initialWidth: 80, cellAttributes: CENTERED }
].map((column) => ({ ...column, hideDefaultActions: true }));

// Turns whatever was thrown into text the user can read.
// Errors raised by our Apex carry their message in error.body.message.
function getErrorMessage(error) {
  return error?.body?.message ?? error?.message ?? "Unexpected error while loading the breeds.";
}

export default class DogBreedExplorer extends LightningElement {
  // The columns the table shows
  columns = COLUMNS;
  // The rows the table shows: the current page of breeds
  rows = [];
  // How many breeds the Dog API has in total
  totalRecords = 0;
  // The page number the table shows; the footer buttons work from it
  currentPage = 1;
  // The number of the last page, so the footer knows when to disable Next
  lastPage = 1;
  // True while a request is running; drives the spinner
  isLoading = false;
  // The message shown when loading failed; undefined means no error
  errorMessage;

  // Counts the requests started. An answer is used only if no newer request has started since,
  // so a slow answer can never overwrite a newer one.
  requestCounter = 0;

  // Runs when the component is added to the page
  connectedCallback() {
    // The assignment asks for page 1 every time the page is opened
    this.loadPage(1);
  }

  // Loads one page from Apex and shows it
  async loadPage(pageNumber) {
    // Take a number for this request; any later request will have a higher one
    this.requestCounter += 1;
    const thisRequest = this.requestCounter;

    // Show the spinner and clear the previous error
    this.isLoading = true;
    this.errorMessage = undefined;

    try {
      // Wait for Apex to call the Dog API and check the org
      const page = await getBreedPage({ pageNumber });

      // A newer request has started: this answer is out of date, so ignore it
      if (thisRequest !== this.requestCounter) {
        return;
      }

      // Copy each breed and add the "In org" flag the table needs; recordId stays on the row for later actions
      this.rows = page.breeds.map((breed) => ({ ...breed, inOrg: Boolean(breed.recordId) }));
      this.totalRecords = page.totalRecords;
      // Remember the position only now: a failed request leaves the footer matching the rows still on screen.
      // If the API sent no paging block, fall back to the page we asked for.
      this.currentPage = page.currentPage ?? pageNumber;
      this.lastPage = page.lastPage ?? this.currentPage;
    } catch (error) {
      // Same check: only the latest request may show an error
      if (thisRequest === this.requestCounter) {
        this.errorMessage = getErrorMessage(error);
      }
    } finally {
      // Hide the spinner, but only if this is still the latest request; an older one must not hide it early
      if (thisRequest === this.requestCounter) {
        this.isLoading = false;
      }
    }
  }

  // True when the table has at least one row to show
  get hasRows() {
    return this.rows.length > 0;
  }

  // True when a request finished without an error and there is nothing to show
  get hasNoRows() {
    return !this.isLoading && !this.errorMessage && !this.hasRows;
  }

  // The footer asked for the page before the current one
  handlePrevious() {
    this.loadPage(this.currentPage - 1);
  }

  // The footer asked for a page: the event detail holds its number
  handleGoToPage(event) {
    this.loadPage(event.detail);
  }
}
