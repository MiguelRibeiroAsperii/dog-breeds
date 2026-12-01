import { LightningElement } from "lwc";
import { NavigationMixin } from "lightning/navigation";
import LightningConfirm from "lightning/confirm";
import { getErrorMessage, matchesSearch, showToast } from "c/dogBreedUtils";
import { formatLabel, LABELS } from "c/dogBreedLabels";
// Called with await, not @wire, because the method is not cacheable
import getBreedPage from "@salesforce/apex/DogBreedController.getBreedPage";
import createBreeds from "@salesforce/apex/DogBreedController.createBreeds";
import deleteBreeds from "@salesforce/apex/DogBreedController.deleteBreeds";
// The Dog Breed object, imported rather than typed as text so Salesforce knows this component depends on it
import DOG_BREED_OBJECT from "@salesforce/schema/Dog_Breed__c";

const CENTERED = { alignment: "center" };

// The table calls this once per row: a breed that is not in the org can be created, one that already is can be
// deleted or opened. The action names are read again in handleRowAction.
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

// Every fieldName must match a property of the row objects built in loadPage().
// The header menu is switched off on every column: it only adds clutter to this table.
const COLUMNS = [
  // The only sortable column: the assignment asks for sorting by Breed Name
  { label: LABELS.columnBreedName, fieldName: "name", type: "text", initialWidth: 160, wrapText: true, sortable: true },
  // No width: the description takes whatever space the other columns leave. The custom type of dogBreedTable wraps
  // it to 3 lines without splitting words with hyphens
  { label: LABELS.columnDescription, fieldName: "description", type: "breedDescription", wrapText: true },
  {
    label: LABELS.columnAverageLifespan,
    fieldName: "averageLifespan",
    type: "number",
    initialWidth: 190,
    cellAttributes: CENTERED,
    typeAttributes: { maximumFractionDigits: 0 }
  },
  // Weights always show one decimal, as they are stored
  {
    label: LABELS.columnMaleWeight,
    fieldName: "maleAverageWeight",
    type: "number",
    initialWidth: 190,
    cellAttributes: CENTERED,
    typeAttributes: { minimumFractionDigits: 1, maximumFractionDigits: 1 }
  },
  {
    label: LABELS.columnFemaleWeight,
    fieldName: "femaleAverageWeight",
    type: "number",
    initialWidth: 200,
    cellAttributes: CENTERED,
    typeAttributes: { minimumFractionDigits: 1, maximumFractionDigits: 1 }
  },
  {
    label: LABELS.columnHypoallergenic,
    fieldName: "hypoallergenic",
    type: "boolean",
    initialWidth: 130,
    cellAttributes: CENTERED
  },
  // Wide enough for "United Kingdom", which was cut off at 110 px
  { label: LABELS.columnOrigin, fieldName: "originCountry", type: "text", initialWidth: 135 },
  { label: LABELS.columnInOrg, fieldName: "inOrg", type: "boolean", initialWidth: 80, cellAttributes: CENTERED },
  { type: "action", fixedWidth: 60, typeAttributes: { rowActions: getRowActions, menuAlignment: "auto" } }
].map((column) => ({ ...column, hideDefaultActions: true }));

// Whole sentences, not words to glue together, so a translation can put the words in whatever order its language
// needs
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

function countBreeds(count) {
  return count === 1 ? LABELS.oneBreed : formatLabel(LABELS.manyBreeds, count);
}

// A toast is small, so only the first three reasons are listed
function summarizeErrors(errors) {
  const shown = errors.slice(0, 3).join(" ");
  const hidden = errors.length - 3;
  return hidden > 0 ? `${shown} ${formatLabel(LABELS.moreErrors, hidden)}` : shown;
}

// Only the fields Apex expects: the row also carries fields the table made up, such as inOrg, and the call to Apex
// should not depend on how the table works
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

export default class DogBreedExplorer extends NavigationMixin(LightningElement) {
  labels = LABELS;
  columns = COLUMNS;
  rows = [];
  // The rows of the page, less the ones the page filter hides
  visibleRows = [];
  totalRecords = 0;
  currentPage = 1;
  lastPage = 1;
  // The Dog API already sends the list by name, so the arrow shows from the start
  sortedBy = "name";
  // Apex sorts the whole list, not just this page
  sortDirection = "asc";
  searchText = "";
  searchAllBreeds = false;
  // The search of all the breeds that is applied; empty means none
  searchTerm = "";
  // The externalId of the ticked rows. Emptied whenever a page is loaded, and a row the page filter hides is unticked,
  // so it never refers to rows the user cannot see.
  selectedIds = [];
  isLoading = false;
  errorMessage;

  // Counts the requests started. An answer is used only if no newer request has started since,
  // so a slow answer can never overwrite a newer one.
  requestCounter = 0;

  connectedCallback() {
    // The assignment asks for page 1 every time the page is opened
    this.loadPage(1);
  }

  // Resolves to false when this request failed, so the caller can undo what depended on it
  async loadPage(pageNumber) {
    this.requestCounter += 1;
    const thisRequest = this.requestCounter;

    this.isLoading = true;
    this.errorMessage = undefined;

    try {
      const page = await getBreedPage({
        pageNumber,
        sortDirection: this.sortDirection,
        searchTerm: this.searchTerm
      });

      // A newer request has started: this answer is out of date
      if (thisRequest !== this.requestCounter) {
        return true;
      }

      this.rows = page.breeds.map((breed) => ({ ...breed, inOrg: Boolean(breed.recordId) }));
      this.selectedIds = [];
      this.updateVisibleRows();
      this.totalRecords = page.totalRecords;
      // Remember the position only now: a failed request leaves the footer matching the rows still on screen.
      // If the API sent no paging block, fall back to the page we asked for.
      this.currentPage = page.currentPage ?? pageNumber;
      this.lastPage = page.lastPage ?? this.currentPage;
      return true;
    } catch (error) {
      // The banner explains why the table is empty; the toast makes sure the failure is noticed even if the user is
      // looking elsewhere
      if (thisRequest === this.requestCounter) {
        this.errorMessage = getErrorMessage(error);
        showToast(this, "error", LABELS.loadFailedTitle, this.errorMessage);
      }
      // A failure of an out-of-date request does not count: the newer request decides what happens next
      return thisRequest !== this.requestCounter;
    } finally {
      // An older request must not hide the spinner early
      if (thisRequest === this.requestCounter) {
        this.isLoading = false;
      }
    }
  }

  // A ticked row that the filter hides is unticked, so the buttons never act on a row the user cannot see
  updateVisibleRows() {
    this.visibleRows = this.isFilteringPage
      ? this.rows.filter((row) => matchesSearch(row.name, this.searchText))
      : this.rows;
    const visibleIds = new Set(this.visibleRows.map((row) => row.externalId));
    if (this.selectedIds.some((id) => !visibleIds.has(id))) {
      this.selectedIds = this.selectedIds.filter((id) => visibleIds.has(id));
    }
  }

  // True when the page has rows, whether the page filter shows them or not
  get hasRows() {
    return this.rows.length > 0;
  }

  get hasNoRows() {
    return !this.isLoading && !this.errorMessage && this.visibleRows.length === 0;
  }

  get isSearching() {
    return this.searchTerm !== "";
  }

  get isFilteringPage() {
    return !this.searchAllBreeds && this.searchText.trim() !== "";
  }

  // The placeholder is also the label read by screen readers
  get searchPlaceholder() {
    return this.searchAllBreeds ? LABELS.searchPlaceholderAll : LABELS.searchPlaceholderPage;
  }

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

  get emptyText() {
    if (this.isFilteringPage) {
      return LABELS.emptyPageFilter;
    }
    return this.isSearching ? LABELS.emptySearch : LABELS.emptyList;
  }

  // The box stays while a search that found nothing is on, because it is how the user gets out of it
  get showSearch() {
    return this.hasRows || this.isSearching;
  }

  get selectedRows() {
    return this.visibleRows.filter((row) => this.selectedIds.includes(row.externalId));
  }

  get rowsToCreate() {
    return this.selectedRows.filter((row) => !row.inOrg);
  }

  get rowsToDelete() {
    return this.selectedRows.filter((row) => row.inOrg);
  }

  get createLabel() {
    return formatLabel(LABELS.createSelected, this.rowsToCreate.length);
  }

  get deleteLabel() {
    return formatLabel(LABELS.deleteSelected, this.rowsToDelete.length);
  }

  get isCreateDisabled() {
    return this.isLoading || this.rowsToCreate.length === 0;
  }

  get isDeleteDisabled() {
    return this.isLoading || this.rowsToDelete.length === 0;
  }

  // A new order starts again from page 1
  async handleSort(event) {
    const previousColumn = this.sortedBy;
    const previousDirection = this.sortDirection;
    this.sortedBy = event.detail.fieldName;
    this.sortDirection = event.detail.sortDirection;

    // If the request fails, the rows on screen are still in the old order, so the arrow goes back to match them
    const succeeded = await this.loadPage(1);
    if (!succeeded) {
      this.sortedBy = previousColumn;
      this.sortDirection = previousDirection;
    }
  }

  handleGoToPage(event) {
    this.loadPage(event.detail);
  }

  handleRetry() {
    this.loadPage(this.currentPage);
  }

  handleRowSelection(event) {
    this.selectedIds = event.detail.selectedRows.map((row) => row.externalId);
  }

  // The page filter follows every key, as it needs no request. A search of all the breeds waits for Enter, except that
  // emptying the box ends it at once.
  handleSearchChange(event) {
    this.searchText = event.target.value ?? "";
    if (!this.searchAllBreeds) {
      this.updateVisibleRows();
    } else if (this.searchText.trim() === "") {
      this.applySearch("");
    }
  }

  // Runs on Enter or the clear button. A search of all the breeds reads the whole list, which takes a moment, so it
  // waits for this deliberate action.
  handleSearchCommit(event) {
    if (this.searchAllBreeds) {
      this.applySearch(event.target.value.trim());
    }
  }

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

  // An empty text ends the search. If the request fails, the previous search is put back to match the rows on
  // screen.
  async applySearch(newTerm) {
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

  handleCreateSelected() {
    this.runAction(() => this.createRows(this.rowsToCreate));
  }

  handleDeleteSelected() {
    this.runAction(() => this.deleteRows(this.rowsToDelete));
  }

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

  // The page reloads after the action even when it failed, because the table may no longer match the org (for example
  // when the record was deleted by someone else in the meantime). An action that returns false did nothing (the user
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

  async createRows(rows) {
    const result = await createBreeds({ breeds: rows.map(toBreedPayload) });
    this.reportResult(result, "create", rows);
  }

  async deleteRows(rows) {
    // Deleting cannot be taken back from this page
    const confirmed = await LightningConfirm.open({
      message: formatLabel(LABELS.deleteConfirmMessage, rows.length === 1 ? rows[0].name : countBreeds(rows.length)),
      variant: "header",
      label: rows.length === 1 ? LABELS.deleteConfirmTitleOne : LABELS.deleteConfirmTitleMany,
      theme: "warning"
    });
    if (!confirmed) {
      return false;
    }
    const result = await deleteBreeds({ recordIds: rows.map((row) => row.recordId) });
    this.reportResult(result, "delete", rows);
    return true;
  }

  navigateToRecord(recordId) {
    this[NavigationMixin.Navigate]({
      type: "standard__recordPage",
      attributes: { recordId, objectApiName: DOG_BREED_OBJECT.objectApiName, actionName: "view" }
    });
  }

  // Apex reports a failed row in the result instead of throwing, so the counts are checked here. A result with no
  // success counts as a failure too: it happens when the record to delete no longer exists.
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
