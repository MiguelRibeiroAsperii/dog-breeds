import { LightningElement } from "lwc";
// Opens a record page; the mixin below gives the component the navigation method
import { NavigationMixin } from "lightning/navigation";
// A ready-made confirmation dialog (OK / Cancel), used before a record is deleted
import LightningConfirm from "lightning/confirm";
// Helpers shared with the other Dog Breeds components: readable error text, toasts and the search rule
import { getErrorMessage, matchesSearch, showToast } from "c/dogBreedUtils";
// Every text the page shows, from Custom Labels, and the helper that fills their placeholders
import { formatLabel, LABELS } from "c/dogBreedLabels";
// The Apex method that returns one page of breeds with the org status of each; called with await, not @wire,
// because the method is not cacheable
import getBreedPage from "@salesforce/apex/DogBreedController.getBreedPage";
// The Apex methods behind the row actions; they save and delete in the user's own permissions and report
// how many rows worked and why the others failed
import createBreeds from "@salesforce/apex/DogBreedController.createBreeds";
import deleteBreeds from "@salesforce/apex/DogBreedController.deleteBreeds";
// The Dog Breed object, imported rather than typed as text so Salesforce knows this component depends on it
import DOG_BREED_OBJECT from "@salesforce/schema/Dog_Breed__c";

// Centers a column: the table applies this to the header and to every cell of the column
const CENTERED = { alignment: "center" };

// Tells the table which actions the menu of a row offers. The table calls it once per row and passes the answer to
// doneCallback: a breed that is not in the org can be created, one that already is can be deleted or opened.
// The action names are read again in handleRowAction.
function getRowActions(row, doneCallback) {
  if (row.inOrg) {
    doneCallback([
      { label: LABELS.actionNavigate, name: "navigate" },
      { label: LABELS.actionDelete, name: "delete" }
    ]);
  } else {
    doneCallback([{ label: LABELS.actionCreate, name: "create" }]);
  }
}

// The table columns. Every fieldName must match a property of the row objects built in loadPage().
// The header menu is switched off on every column (see the map below): it only adds clutter to this table.
const COLUMNS = [
  // The name is the main identifier: fixed width, wraps if a name is long. It is the only sortable column: the
  // assignment asks for sorting by Breed Name, which makes the header clickable.
  { label: LABELS.columnBreedName, fieldName: "name", type: "text", initialWidth: 160, wrapText: true, sortable: true },
  // No width: the description takes whatever space the other columns leave. It uses the custom type of dogBreedTable,
  // which wraps the text to 3 lines without splitting words with hyphens
  { label: LABELS.columnDescription, fieldName: "description", type: "breedDescription", wrapText: true },
  // Whole years; the number type formats the value, and the column is centered. The label uses the words of the
  // assignment, with the unit added, and the width is what the full header needs
  {
    label: LABELS.columnAverageLifespan,
    fieldName: "averageLifespan",
    type: "number",
    initialWidth: 190,
    cellAttributes: CENTERED,
    typeAttributes: { maximumFractionDigits: 0 }
  },
  // Weights always show one decimal, as they are stored; the label again follows the assignment
  {
    label: LABELS.columnMaleWeight,
    fieldName: "maleAverageWeight",
    type: "number",
    initialWidth: 190,
    cellAttributes: CENTERED,
    typeAttributes: { minimumFractionDigits: 1, maximumFractionDigits: 1 }
  },
  // Same as above; the longer label needs a little more room
  {
    label: LABELS.columnFemaleWeight,
    fieldName: "femaleAverageWeight",
    type: "number",
    initialWidth: 200,
    cellAttributes: CENTERED,
    typeAttributes: { minimumFractionDigits: 1, maximumFractionDigits: 1 }
  },
  // The boolean type draws a check mark for true and nothing for false; centered under its header
  {
    label: LABELS.columnHypoallergenic,
    fieldName: "hypoallergenic",
    type: "boolean",
    initialWidth: 130,
    cellAttributes: CENTERED
  },
  // Wide enough for the longest country names, such as "United Kingdom", which were cut off at 110 px
  { label: LABELS.columnOrigin, fieldName: "originCountry", type: "text", initialWidth: 135 },
  // Whether the breed already exists as a record in the org (calculated in loadPage); centered like the other tick box
  { label: LABELS.columnInOrg, fieldName: "inOrg", type: "boolean", initialWidth: 80, cellAttributes: CENTERED },
  // The row menu (the small arrow at the end of each row); its entries depend on the row, see getRowActions
  { type: "action", fixedWidth: 60, typeAttributes: { rowActions: getRowActions, menuAlignment: "auto" } }
].map((column) => ({ ...column, hideDefaultActions: true }));

// The texts each action uses in its toasts. Whole sentences, not words to glue together, so a translation can put
// the words in whatever order its language needs.
const ACTION_TEXT = {
  create: {
    failedTitle: LABELS.createFailedTitle,
    partialTitle: LABELS.createdPartialTitle,
    successTitle: LABELS.createdTitle,
    doneOne: LABELS.createdOne,
    doneMany: LABELS.createdMany
  },
  delete: {
    failedTitle: LABELS.deleteFailedTitle,
    partialTitle: LABELS.deletedPartialTitle,
    successTitle: LABELS.deletedTitle,
    doneOne: LABELS.deletedOne,
    doneMany: LABELS.deletedMany
  }
};

// "1 breed" or "3 breeds": the count together with the correct form of the word
function countBreeds(count) {
  return count === 1 ? LABELS.oneBreed : formatLabel(LABELS.manyBreeds, count);
}

// Joins the reasons of the failed rows into one sentence. A toast is small, so only the first three are listed.
function summarizeErrors(errors) {
  const shown = errors.slice(0, 3).join(" ");
  const hidden = errors.length - 3;
  return hidden > 0 ? `${shown} ${formatLabel(LABELS.moreErrors, hidden)}` : shown;
}

// Copies from a table row only the fields Apex expects. The row also carries fields the table made up, such as inOrg,
// and the call to Apex should not depend on how the table works.
function toBreedPayload(row) {
  return {
    externalId: row.externalId,
    name: row.name,
    description: row.description,
    averageLifespan: row.averageLifespan,
    maleAverageWeight: row.maleAverageWeight,
    femaleAverageWeight: row.femaleAverageWeight,
    hypoallergenic: row.hypoallergenic,
    originCountry: row.originCountry
  };
}

// NavigationMixin adds the navigation method used by the "Navigate to record" action
export default class DogBreedExplorer extends NavigationMixin(LightningElement) {
  // The texts the template shows (labels.tryAgain and so on)
  labels = LABELS;
  // The columns the table shows
  columns = COLUMNS;
  // The current page of breeds, as Apex sent it
  rows = [];
  // The rows the table shows: the rows of the page, less the ones the page filter hides. Worked out by
  // updateVisibleRows whenever the rows, the search text or the kind of search change.
  visibleRows = [];
  // How many breeds the Dog API has in total
  totalRecords = 0;
  // The page number the table shows; the footer buttons work from it
  currentPage = 1;
  // The number of the last page, so the footer knows when to disable Next
  lastPage = 1;
  // The column the table is sorted by. Breed Name is the only sortable column, and it is the order the Dog API already
  // uses, so the arrow shows from the start without any extra work.
  sortedBy = "name";
  // The sort direction: "asc" (A to Z) or "desc" (Z to A). Apex sorts the whole list, not just this page.
  sortDirection = "asc";
  // The text in the search box, as typed. While "Search all breeds" is off, it filters the rows of the page on screen.
  searchText = "";
  // True when the box searches all the breeds of the Dog API (on Enter) instead of filtering the page on screen
  searchAllBreeds = false;
  // The search of all the breeds that is applied, without the spaces around it; empty means none. Apex looks for it
  // in the names of all the breeds, not only of this page, and the table shows the matches page by page.
  searchTerm = "";
  // The ids (externalId) of the rows the user ticked in the table. Only rows on screen can be ticked: the selection
  // is emptied whenever a page is loaded, and a row the page filter hides is unticked, so it never refers to rows
  // the user cannot see.
  selectedIds = [];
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

  // Loads one page from Apex in the current sort direction, among the breeds that match the search, and shows it.
  // Resolves to false when this request failed, so the caller can undo what depended on it; true otherwise.
  async loadPage(pageNumber) {
    // Take a number for this request; any later request will have a higher one
    this.requestCounter += 1;
    const thisRequest = this.requestCounter;

    // Show the spinner and clear the previous error
    this.isLoading = true;
    this.errorMessage = undefined;

    try {
      // Wait for Apex to call the Dog API and check the org. Apex builds the page in the chosen direction from the
      // whole list, and keeps only the breeds that match the search, so Next and Previous keep the order the user
      // picked and the search the user made.
      const page = await getBreedPage({
        pageNumber,
        sortDirection: this.sortDirection,
        searchTerm: this.searchTerm
      });

      // A newer request has started: this answer is out of date, so ignore it
      if (thisRequest !== this.requestCounter) {
        return true;
      }

      // Copy each breed and add the "In org" flag the table needs; recordId stays on the row for later actions
      this.rows = page.breeds.map((breed) => ({ ...breed, inOrg: Boolean(breed.recordId) }));
      // The new page has new rows, so whatever was ticked before no longer applies
      this.selectedIds = [];
      // The page filter, if there is one, applies to the new rows too
      this.updateVisibleRows();
      this.totalRecords = page.totalRecords;
      // Remember the position only now: a failed request leaves the footer matching the rows still on screen.
      // If the API sent no paging block, fall back to the page we asked for.
      this.currentPage = page.currentPage ?? pageNumber;
      this.lastPage = page.lastPage ?? this.currentPage;
      return true;
    } catch (error) {
      // Same check: only the latest request may show an error. The banner stays on the page and explains why the
      // table is empty; the toast makes sure the failure is noticed even if the user is looking elsewhere.
      if (thisRequest === this.requestCounter) {
        this.errorMessage = getErrorMessage(error);
        showToast(this, "error", LABELS.loadFailedTitle, this.errorMessage);
      }
      // A failure of an out-of-date request does not count: the newer request decides what happens next
      return thisRequest !== this.requestCounter;
    } finally {
      // Hide the spinner, but only if this is still the latest request; an older one must not hide it early
      if (thisRequest === this.requestCounter) {
        this.isLoading = false;
      }
    }
  }

  // Works out the rows the table shows: all the rows of the page, or only those whose name matches the page filter.
  // A ticked row that the filter hides is unticked, so the buttons above the table never act on a row the user
  // cannot see.
  updateVisibleRows() {
    this.visibleRows = this.isFilteringPage
      ? this.rows.filter((row) => matchesSearch(row.name, this.searchText))
      : this.rows;
    const visibleIds = new Set(this.visibleRows.map((row) => row.externalId));
    if (this.selectedIds.some((id) => !visibleIds.has(id))) {
      this.selectedIds = this.selectedIds.filter((id) => visibleIds.has(id));
    }
  }

  // True when the page has at least one row, whether the page filter shows it or not
  get hasRows() {
    return this.rows.length > 0;
  }

  // True when a request finished without an error and the table has nothing to show
  get hasNoRows() {
    return !this.isLoading && !this.errorMessage && this.visibleRows.length === 0;
  }

  // True while a search of all the breeds is applied
  get isSearching() {
    return this.searchTerm !== "";
  }

  // True while the search box filters the rows of the page on screen
  get isFilteringPage() {
    return !this.searchAllBreeds && this.searchText.trim() !== "";
  }

  // What the search box offers, which depends on where it looks; it is also the label read by screen readers
  get searchPlaceholder() {
    return this.searchAllBreeds ? LABELS.searchPlaceholderAll : LABELS.searchPlaceholderPage;
  }

  // The line above the table. Without a search it tells how many breeds the Dog API has (nothing until the first
  // answer arrives); with a search of all the breeds it tells how many breeds match; with the page filter it tells
  // how many breeds of the page match.
  get totalText() {
    if (this.isSearching) {
      const label = this.totalRecords === 1 ? LABELS.searchMatchesOne : LABELS.searchMatchesMany;
      return formatLabel(label, countBreeds(this.totalRecords), this.searchTerm);
    }
    if (this.isFilteringPage) {
      return formatLabel(
        LABELS.pageFilterMatches,
        this.visibleRows.length,
        countBreeds(this.rows.length),
        this.searchText.trim()
      );
    }
    return this.totalRecords ? formatLabel(LABELS.totalAvailable, this.totalRecords) : "";
  }

  // What the table area says when there is no breed to show
  get emptyText() {
    if (this.isFilteringPage) {
      return LABELS.emptyPageFilter;
    }
    return this.isSearching ? LABELS.emptySearch : LABELS.emptyList;
  }

  // True when the search box has to be on the page: once there are breeds, and also while a search that found nothing
  // is on, because the box is how the user gets out of it
  get showSearch() {
    return this.hasRows || this.isSearching;
  }

  // The ticked rows, as row objects of the rows on screen
  get selectedRows() {
    return this.visibleRows.filter((row) => this.selectedIds.includes(row.externalId));
  }

  // Ticked breeds that are not in the org yet: these are the ones "Create selected" creates
  get rowsToCreate() {
    return this.selectedRows.filter((row) => !row.inOrg);
  }

  // Ticked breeds that already are in the org: these are the ones "Delete selected" deletes
  get rowsToDelete() {
    return this.selectedRows.filter((row) => row.inOrg);
  }

  // The button labels carry the count, so the user sees how many breeds a click will create or delete
  get createLabel() {
    return formatLabel(LABELS.createSelected, this.rowsToCreate.length);
  }

  get deleteLabel() {
    return formatLabel(LABELS.deleteSelected, this.rowsToDelete.length);
  }

  // A button is off while there is nothing for it to do, and while a request is running
  get isCreateDisabled() {
    return this.isLoading || this.rowsToCreate.length === 0;
  }

  get isDeleteDisabled() {
    return this.isLoading || this.rowsToDelete.length === 0;
  }

  // The user clicked the Breed Name header: the event detail holds the column and the direction. The Dog API has no
  // sort option, so Apex builds the requested order from the whole list, and the table starts again from page 1 of it.
  async handleSort(event) {
    const previousColumn = this.sortedBy;
    const previousDirection = this.sortDirection;
    this.sortedBy = event.detail.fieldName;
    this.sortDirection = event.detail.sortDirection;

    // If the request fails, the rows on screen are still in the old order, so the arrow must go back to match them
    const succeeded = await this.loadPage(1);
    if (!succeeded) {
      this.sortedBy = previousColumn;
      this.sortDirection = previousDirection;
    }
  }

  // The footer asked for a page: the event detail holds its number
  handleGoToPage(event) {
    this.loadPage(event.detail);
  }

  // The "Try again" button of the error banner: loads the page the user was on (page 1 if nothing was ever loaded)
  handleRetry() {
    this.loadPage(this.currentPage);
  }

  // The user ticked or unticked rows: the event detail holds all the rows that are ticked now
  handleRowSelection(event) {
    this.selectedIds = event.detail.selectedRows.map((row) => row.externalId);
  }

  // The user changed the text of the search box: a key, or the clear button. The page filter follows every key, as it
  // needs no request. A search of all the breeds waits for Enter, except that emptying the box ends it at once.
  handleSearchChange(event) {
    this.searchText = event.target.value ?? "";
    if (!this.searchAllBreeds) {
      this.updateVisibleRows();
    } else if (this.searchText.trim() === "") {
      this.applySearch("");
    }
  }

  // The user pressed Enter in the search box, or its clear button. Only a search of all the breeds starts here: it
  // runs in Apex over the whole list, which takes a moment, so it waits for this deliberate action.
  handleSearchCommit(event) {
    if (this.searchAllBreeds) {
      this.applySearch(event.target.value.trim());
    }
  }

  // The user ticked or unticked "Search all breeds". Ticking it searches all the breeds for the words already in the
  // box, if any; unticking it ends that search, and the box filters the page on screen again.
  async handleSearchScopeChange(event) {
    const searchAll = event.target.checked;
    this.searchAllBreeds = searchAll;
    const succeeded = await this.applySearch(searchAll ? this.searchText.trim() : "");
    // If the request failed, the rows on screen still belong to the search before, so the box goes back to match them
    if (!succeeded) {
      this.searchAllBreeds = !searchAll;
    }
    this.updateVisibleRows();
  }

  // Applies a search of all the breeds (an empty text ends it) and loads page 1 of its result. Resolves to false when
  // the request failed: the rows on screen still belong to the search before, so that one is put back.
  async applySearch(newTerm) {
    // The same search again would only repeat the same request
    if (newTerm === this.searchTerm) {
      return true;
    }
    const previousTerm = this.searchTerm;
    this.searchTerm = newTerm;
    const succeeded = await this.loadPage(1);
    if (!succeeded) {
      this.searchTerm = previousTerm;
    }
    return succeeded;
  }

  // The "Create selected" button: creates every ticked breed that is not in the org yet
  handleCreateSelected() {
    this.runAction(() => this.createRows(this.rowsToCreate));
  }

  // The "Delete selected" button: deletes every ticked breed that is in the org, after a confirmation
  handleDeleteSelected() {
    this.runAction(() => this.deleteRows(this.rowsToDelete));
  }

  // The user picked an entry of a row menu: the event detail holds the action name and the row it was chosen on
  handleRowAction(event) {
    const { action, row } = event.detail;
    switch (action.name) {
      case "create":
        this.runAction(() => this.createRows([row]));
        break;
      case "delete":
        this.runAction(() => this.deleteRows([row]));
        break;
      case "navigate":
        // Leaving the page needs no spinner and no refresh
        this.navigateToRecord(row.recordId);
        break;
      default:
        break;
    }
  }

  // Runs an action that changes data, always in the same way: spinner on, run it, tell the user what happened,
  // then reload the current page so the "In org" column and the row menus show the new situation.
  // The reload also happens when the action failed, because the table may no longer match the org (for example when
  // the record was deleted by someone else in the meantime). An action that returns false did nothing (the user
  // cancelled), so there is nothing to reload.
  async runAction(action) {
    // The spinner already blocks the table; this stops a second action while one is still running
    if (this.isLoading) {
      return;
    }
    this.isLoading = true;
    try {
      const didSomething = await action();
      if (didSomething === false) {
        this.isLoading = false;
        return;
      }
    } catch (error) {
      // The call itself failed, for example a lost connection or a missing permission on the Apex class
      showToast(this, "error", LABELS.actionFailedTitle, getErrorMessage(error));
    }
    // loadPage keeps the spinner on until the reload ends, then switches it off
    await this.loadPage(this.currentPage);
  }

  // Creates records from the data of the given rows; one row (the row menu) and many rows (the button) work the same
  async createRows(rows) {
    const result = await createBreeds({ breeds: rows.map(toBreedPayload) });
    this.reportResult(result, "create", rows);
  }

  // Deletes the records of the given rows, after asking the user to confirm
  async deleteRows(rows) {
    // Deleting cannot be taken back from this page, so the user must agree first; the message says how many go
    const confirmed = await LightningConfirm.open({
      message: formatLabel(LABELS.deleteConfirmMessage, rows.length === 1 ? rows[0].name : countBreeds(rows.length)),
      variant: "header",
      label: rows.length === 1 ? LABELS.deleteConfirmTitleOne : LABELS.deleteConfirmTitleMany,
      theme: "warning"
    });
    if (!confirmed) {
      // Tells runAction that nothing happened
      return false;
    }
    const result = await deleteBreeds({ recordIds: rows.map((row) => row.recordId) });
    this.reportResult(result, "delete", rows);
    // The user went through with it, so runAction must reload the table
    return true;
  }

  // Opens the record page of the breed in the org
  navigateToRecord(recordId) {
    this[NavigationMixin.Navigate]({
      type: "standard__recordPage",
      attributes: { recordId, objectApiName: DOG_BREED_OBJECT.objectApiName, actionName: "view" }
    });
  }

  // Shows the outcome of createBreeds or deleteBreeds as one toast with the counts: green when every row worked,
  // yellow when some did and some did not, red when none did. Apex reports a failed row in the result instead of
  // throwing, so the counts are checked here. A result with no success counts as a failure too: it happens when the
  // record to delete no longer exists, and then nothing was changed.
  reportResult(result, action, rows) {
    const text = ACTION_TEXT[action];
    const { successCount, failureCount, errors } = result;

    if (successCount === 0) {
      const reason = errors.length > 0 ? summarizeErrors(errors) : LABELS.nothingChanged;
      showToast(this, "error", formatLabel(text.failedTitle, countBreeds(rows.length)), reason);
    } else if (failureCount > 0) {
      showToast(
        this,
        "warning",
        formatLabel(text.partialTitle, countBreeds(successCount), failureCount),
        summarizeErrors(errors)
      );
    } else {
      // A single breed is named; for several the count in the title is enough
      const message = rows.length === 1 ? formatLabel(text.doneOne, rows[0].name) : text.doneMany;
      showToast(this, "success", formatLabel(text.successTitle, countBreeds(successCount)), message);
    }
  }
}
