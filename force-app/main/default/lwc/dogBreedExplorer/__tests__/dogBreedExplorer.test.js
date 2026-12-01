import { createElement } from "lwc";
import DogBreedExplorer from "c/dogBreedExplorer";
import getBreedPage from "@salesforce/apex/DogBreedController.getBreedPage";
import createBreeds from "@salesforce/apex/DogBreedController.createBreeds";
import deleteBreeds from "@salesforce/apex/DogBreedController.deleteBreeds";
import LightningConfirm from "lightning/confirm";
import { NavigationMixin } from "lightning/navigation";

// The Apex methods are replaced by mocks, so no test reaches the org or the Dog API
jest.mock("@salesforce/apex/DogBreedController.getBreedPage", () => ({ default: jest.fn() }), { virtual: true });
jest.mock("@salesforce/apex/DogBreedController.createBreeds", () => ({ default: jest.fn() }), { virtual: true });
jest.mock("@salesforce/apex/DogBreedController.deleteBreeds", () => ({ default: jest.fn() }), { virtual: true });

// The standard stub of the navigation mixin does nothing; this one records the page it was asked to open
jest.mock(
  "lightning/navigation",
  () => {
    const Navigate = Symbol("Navigate");
    const mixin = (Base) =>
      class extends Base {
        [Navigate](pageReference) {
          mixin.lastPageReference = pageReference;
        }
      };
    mixin.Navigate = Navigate;
    return { NavigationMixin: mixin };
  },
  { virtual: true }
);

// Lets every pending promise, and the render that follows, finish: ten turns of the promise queue are more than the
// component ever needs to settle after one user action
const flushPromises = () =>
  Array.from({ length: 10 }).reduce((chain) => chain.then(() => undefined), Promise.resolve());

// One breed as Apex sends it; recordId is set when the breed already exists in the org
function breed(name, recordId) {
  return {
    externalId: `api-${name}`,
    name,
    description: `About ${name}`,
    averageLifespan: 12,
    maleAverageWeight: 30.5,
    femaleAverageWeight: 25.5,
    hypoallergenic: false,
    originCountry: "Germany",
    recordId
  };
}

// A page as Apex sends it
function page(breeds, { currentPage = 1, lastPage = 3, totalRecords = 25 } = {}) {
  return { breeds, currentPage, lastPage, totalRecords, nextPage: currentPage < lastPage ? currentPage + 1 : null };
}

// Puts the component on the page and waits for the first answer
async function createExplorer() {
  const element = createElement("c-dog-breed-explorer", { is: DogBreedExplorer });
  document.body.appendChild(element);
  await flushPromises();
  return element;
}

// The parts of the component the tests look at or poke
const getTable = (element) => element.shadowRoot.querySelector("c-dog-breed-table");
const getFooter = (element) => element.shadowRoot.querySelector("c-dog-breed-pagination");
const getSearch = (element) => element.shadowRoot.querySelector("lightning-input.search-box");
const getScope = (element) => element.shadowRoot.querySelector("lightning-input.search-scope");
const getButton = (element, labelStart) =>
  [...element.shadowRoot.querySelectorAll("lightning-button")].find((button) => button.label.startsWith(labelStart));

// Collects the toasts the component raises
function listenForToasts(element) {
  const toasts = [];
  element.addEventListener("lightning__showtoast", (event) => toasts.push(event.detail));
  return toasts;
}

// Chooses an entry of a row menu, as the table does
function pickRowAction(element, name, row) {
  getTable(element).dispatchEvent(new CustomEvent("rowaction", { detail: { action: { name }, row } }));
}

// Types text in the search box, as the user does key by key: the box reports the change
async function type(element, text) {
  const input = getSearch(element);
  input.value = text;
  input.dispatchEvent(new CustomEvent("change"));
  await flushPromises();
}

// Ticks or unticks "Search all breeds"
async function setSearchAllBreeds(element, checked) {
  const scope = getScope(element);
  scope.checked = checked;
  scope.dispatchEvent(new CustomEvent("change"));
  await flushPromises();
}

// Searches all the breeds: ticks "Search all breeds" if needed, types the text and presses Enter
async function searchAllBreeds(element, text) {
  if (!getScope(element).checked) {
    await setSearchAllBreeds(element, true);
  }
  await type(element, text);
  getSearch(element).dispatchEvent(new CustomEvent("commit"));
  await flushPromises();
}

// The names of the rows the table shows
const shownNames = (element) => getTable(element).data.map((row) => row.name);

describe("c-dog-breed-explorer", () => {
  beforeEach(() => {
    getBreedPage.mockResolvedValue(page([breed("Akita", "001"), breed("Beagle")]));
    createBreeds.mockResolvedValue({ successCount: 1, failureCount: 0, errors: [] });
    deleteBreeds.mockResolvedValue({ successCount: 1, failureCount: 0, errors: [] });
    LightningConfirm.open = jest.fn().mockResolvedValue(true);
  });

  afterEach(() => {
    while (document.body.firstChild) {
      document.body.removeChild(document.body.firstChild);
    }
    jest.clearAllMocks();
  });

  describe("loading", () => {
    it("opens on page 1, from A to Z, without a search", async () => {
      await createExplorer();
      expect(getBreedPage).toHaveBeenCalledWith({ pageNumber: 1, sortDirection: "asc", searchTerm: "" });
    });

    it("shows the rows with the In org flag, and the footer", async () => {
      const element = await createExplorer();

      const rows = getTable(element).data;
      expect(rows.map((row) => [row.name, row.inOrg])).toEqual([
        ["Akita", true],
        ["Beagle", false]
      ]);
      expect(getFooter(element).currentPage).toBe(1);
      expect(getFooter(element).lastPage).toBe(3);
      expect(element.shadowRoot.textContent).toContain("25 breeds available from the Dog API");
    });

    it("hides the footer and says so when there are no breeds", async () => {
      getBreedPage.mockResolvedValue(page([], { lastPage: 1, totalRecords: 0 }));
      const element = await createExplorer();

      expect(getFooter(element)).toBeNull();
      expect(element.shadowRoot.textContent).toContain("No breeds to show.");
    });

    it("shows the error, raises a toast and reloads on Try again", async () => {
      getBreedPage.mockRejectedValueOnce({ body: { message: "Could not reach the Dog API." } });
      const element = createElement("c-dog-breed-explorer", { is: DogBreedExplorer });
      const toasts = listenForToasts(element);
      document.body.appendChild(element);
      await flushPromises();

      expect(element.shadowRoot.querySelector('[role="alert"]').textContent).toContain("Could not reach the Dog API.");
      expect(toasts).toHaveLength(1);
      expect(toasts[0].variant).toBe("error");

      getButton(element, "Try again").click();
      await flushPromises();

      expect(element.shadowRoot.querySelector('[role="alert"]')).toBeNull();
      expect(getTable(element).data).toHaveLength(2);
    });

    it("ignores an answer that arrives after a newer request was made", async () => {
      // The first request is slow, the second one is fast: the slow answer must not replace the fast one
      let answerSlowRequest;
      getBreedPage.mockReset();
      getBreedPage.mockImplementationOnce(
        () =>
          new Promise((resolve) => {
            answerSlowRequest = resolve;
          })
      );
      const element = createElement("c-dog-breed-explorer", { is: DogBreedExplorer });
      document.body.appendChild(element);
      await flushPromises();

      getBreedPage.mockResolvedValueOnce(page([breed("Newer")], { currentPage: 2 }));
      getFooter(element);
      element.shadowRoot
        .querySelector("c-dog-breed-table")
        .dispatchEvent(new CustomEvent("sort", { detail: { fieldName: "name", sortDirection: "desc" } }));
      await flushPromises();
      answerSlowRequest(page([breed("Older")]));
      await flushPromises();

      expect(getTable(element).data.map((row) => row.name)).toEqual(["Newer"]);
    });
  });

  describe("sorting and paging", () => {
    it("asks Apex for the whole list in the new direction, from page 1", async () => {
      const element = await createExplorer();

      getTable(element).dispatchEvent(
        new CustomEvent("sort", { detail: { fieldName: "name", sortDirection: "desc" } })
      );
      await flushPromises();

      expect(getBreedPage).toHaveBeenLastCalledWith({ pageNumber: 1, sortDirection: "desc", searchTerm: "" });
      expect(getTable(element).sortedDirection).toBe("desc");
    });

    it("puts the sort arrow back when the new order could not be loaded", async () => {
      const element = await createExplorer();
      getBreedPage.mockRejectedValueOnce({ body: { message: "Down." } });

      getTable(element).dispatchEvent(
        new CustomEvent("sort", { detail: { fieldName: "name", sortDirection: "desc" } })
      );
      await flushPromises();

      expect(getTable(element).sortedDirection).toBe("asc");
    });

    it("loads the page the footer asks for, keeping the sort and the search", async () => {
      const element = await createExplorer();
      await searchAllBreeds(element, "retr");

      getFooter(element).dispatchEvent(new CustomEvent("gotopage", { detail: 2 }));
      await flushPromises();

      expect(getBreedPage).toHaveBeenLastCalledWith({ pageNumber: 2, sortDirection: "asc", searchTerm: "retr" });
    });
  });

  describe("filter of the page on screen (bonus 2, the default)", () => {
    it("filters the rows of the page as the user types, without calling Apex", async () => {
      const element = await createExplorer();
      getBreedPage.mockClear();

      await type(element, "  AKI ");

      expect(shownNames(element)).toEqual(["Akita"]);
      expect(getBreedPage).not.toHaveBeenCalled();
      expect(element.shadowRoot.textContent).toContain('1 of 2 breeds on this page match "AKI"');
    });

    it("does not call Apex when Enter is pressed", async () => {
      const element = await createExplorer();
      getBreedPage.mockClear();

      await type(element, "aki");
      getSearch(element).dispatchEvent(new CustomEvent("commit"));
      await flushPromises();

      expect(getBreedPage).not.toHaveBeenCalled();
    });

    it("shows every row of the page again when the box is emptied", async () => {
      const element = await createExplorer();
      await type(element, "aki");

      await type(element, "");

      expect(shownNames(element)).toEqual(["Akita", "Beagle"]);
      expect(element.shadowRoot.textContent).toContain("25 breeds available from the Dog API");
    });

    it("keeps the footer and says so when no breed of the page matches", async () => {
      const element = await createExplorer();

      await type(element, "zzz");

      expect(shownNames(element)).toEqual([]);
      expect(getFooter(element)).not.toBeNull();
      expect(element.shadowRoot.textContent).toContain("No breed on this page matches your search.");
    });

    it("filters the next page with the same text", async () => {
      const element = await createExplorer();
      await type(element, "collie");
      getBreedPage.mockResolvedValueOnce(page([breed("Border Collie"), breed("Boxer")], { currentPage: 2 }));

      getFooter(element).dispatchEvent(new CustomEvent("gotopage", { detail: 2 }));
      await flushPromises();

      // The filter is not sent to Apex: it only ever looks at the page on screen
      expect(getBreedPage).toHaveBeenLastCalledWith({ pageNumber: 2, sortDirection: "asc", searchTerm: "" });
      expect(shownNames(element)).toEqual(["Border Collie"]);
    });

    it("unticks a row the filter hides, so the buttons never act on a row the user cannot see", async () => {
      const element = await createExplorer();
      const rows = getTable(element).data;
      getTable(element).dispatchEvent(new CustomEvent("rowselection", { detail: { selectedRows: rows } }));
      await flushPromises();
      expect(getButton(element, "Create selected").label).toBe("Create selected (1)");

      // Beagle, the breed that can be created, is hidden
      await type(element, "aki");
      expect(getButton(element, "Create selected").label).toBe("Create selected (0)");
      expect(getButton(element, "Delete selected").label).toBe("Delete selected (1)");

      // It stays unticked when it is shown again
      await type(element, "");
      expect(getButton(element, "Create selected").label).toBe("Create selected (0)");
    });
  });

  describe("search of all the breeds (bonus 2, with Search all breeds ticked)", () => {
    it("searches all breeds from page 1 with the trimmed text and tells how many match", async () => {
      const element = await createExplorer();
      getBreedPage.mockResolvedValueOnce(page([breed("Golden Retriever")], { lastPage: 1, totalRecords: 1 }));

      await searchAllBreeds(element, "  gold retr ");

      expect(getBreedPage).toHaveBeenLastCalledWith({ pageNumber: 1, sortDirection: "asc", searchTerm: "gold retr" });
      expect(shownNames(element)).toEqual(["Golden Retriever"]);
      expect(element.shadowRoot.textContent).toContain('1 breed matches "gold retr"');
    });

    it("waits for Enter while the text is being typed", async () => {
      const element = await createExplorer();
      await setSearchAllBreeds(element, true);
      getBreedPage.mockClear();

      await type(element, "ak");

      expect(getBreedPage).not.toHaveBeenCalled();
      // The rows of the page are not filtered either: the search applies on Enter
      expect(shownNames(element)).toEqual(["Akita", "Beagle"]);
    });

    it("does not repeat the request when the same text is searched again", async () => {
      const element = await createExplorer();
      await searchAllBreeds(element, "akita");
      getBreedPage.mockClear();

      await searchAllBreeds(element, "akita");

      expect(getBreedPage).not.toHaveBeenCalled();
    });

    it("keeps the search box and says so when nothing matches", async () => {
      const element = await createExplorer();
      getBreedPage.mockResolvedValueOnce(page([], { lastPage: 1, totalRecords: 0 }));

      await searchAllBreeds(element, "zzz");

      expect(getSearch(element)).not.toBeNull();
      expect(element.shadowRoot.textContent).toContain("No breed matches your search.");
    });

    it("keeps the previous search when the new one fails, and the typed text so Enter can retry it", async () => {
      const element = await createExplorer();
      await setSearchAllBreeds(element, true);
      getBreedPage.mockRejectedValueOnce({ body: { message: "Down." } });

      await searchAllBreeds(element, "akita");

      // The total line shows the situation of the rows on screen, which still belong to no search
      expect(element.shadowRoot.textContent).toContain("25 breeds available from the Dog API");
      expect(getSearch(element).value).toBe("akita");

      getSearch(element).dispatchEvent(new CustomEvent("commit"));
      await flushPromises();
      expect(getBreedPage).toHaveBeenLastCalledWith({ pageNumber: 1, sortDirection: "asc", searchTerm: "akita" });
    });

    it("ends the search when the box is emptied", async () => {
      const element = await createExplorer();
      await searchAllBreeds(element, "akita");
      getBreedPage.mockClear();

      await type(element, "");

      expect(getBreedPage).toHaveBeenCalledWith({ pageNumber: 1, sortDirection: "asc", searchTerm: "" });
    });

    it("searches the words already typed as soon as it is ticked", async () => {
      const element = await createExplorer();
      await type(element, "beag");
      getBreedPage.mockClear();
      getBreedPage.mockResolvedValueOnce(page([breed("Beagle"), breed("Beagle Harrier")], { totalRecords: 2 }));

      await setSearchAllBreeds(element, true);

      expect(getBreedPage).toHaveBeenCalledWith({ pageNumber: 1, sortDirection: "asc", searchTerm: "beag" });
      expect(shownNames(element)).toEqual(["Beagle", "Beagle Harrier"]);
    });

    it("ends the search when it is unticked, and the box filters the page again", async () => {
      const element = await createExplorer();
      await searchAllBreeds(element, "aki");
      getBreedPage.mockClear();

      await setSearchAllBreeds(element, false);

      expect(getBreedPage).toHaveBeenCalledWith({ pageNumber: 1, sortDirection: "asc", searchTerm: "" });
      expect(shownNames(element)).toEqual(["Akita"]);
      expect(element.shadowRoot.textContent).toContain('1 of 2 breeds on this page match "aki"');
    });

    it("is unticked again when the search it starts cannot be loaded", async () => {
      const element = await createExplorer();
      await type(element, "aki");
      getBreedPage.mockRejectedValueOnce({ body: { message: "Down." } });

      await setSearchAllBreeds(element, true);

      expect(getScope(element).checked).toBe(false);
      // Back to the page filter, which still applies to the rows on screen
      expect(shownNames(element)).toEqual(["Akita"]);
    });
  });

  describe("row actions", () => {
    it("creates the breed of the row with only the fields Apex expects, then reloads", async () => {
      const element = await createExplorer();
      const toasts = listenForToasts(element);
      const row = getTable(element).data[1];
      getBreedPage.mockClear();

      pickRowAction(element, "create", row);
      await flushPromises();

      const payload = createBreeds.mock.calls[0][0].breeds[0];
      expect(payload.name).toBe("Beagle");
      expect(payload).not.toHaveProperty("inOrg");
      expect(payload).not.toHaveProperty("recordId");
      expect(toasts[0]).toMatchObject({ variant: "success", title: "1 breed created" });
      expect(getBreedPage).toHaveBeenCalledWith({ pageNumber: 1, sortDirection: "asc", searchTerm: "" });
    });

    it("shows an error toast when the create failed", async () => {
      createBreeds.mockResolvedValue({
        successCount: 0,
        failureCount: 1,
        errors: ["Beagle: already exists in the org"]
      });
      const element = await createExplorer();
      const toasts = listenForToasts(element);

      pickRowAction(element, "create", getTable(element).data[1]);
      await flushPromises();

      expect(toasts[0]).toMatchObject({ variant: "error", title: "Could not create 1 breed" });
      expect(toasts[0].message).toContain("already exists");
    });

    it("deletes the record after the user confirms, then reloads", async () => {
      const element = await createExplorer();
      const toasts = listenForToasts(element);
      getBreedPage.mockClear();

      pickRowAction(element, "delete", getTable(element).data[0]);
      await flushPromises();

      expect(LightningConfirm.open).toHaveBeenCalledTimes(1);
      expect(deleteBreeds).toHaveBeenCalledWith({ recordIds: ["001"] });
      expect(toasts[0]).toMatchObject({ variant: "success", title: "1 breed deleted" });
      expect(getBreedPage).toHaveBeenCalledTimes(1);
    });

    it("does nothing, and does not reload, when the user cancels the confirmation", async () => {
      LightningConfirm.open = jest.fn().mockResolvedValue(false);
      const element = await createExplorer();
      getBreedPage.mockClear();

      pickRowAction(element, "delete", getTable(element).data[0]);
      await flushPromises();

      expect(deleteBreeds).not.toHaveBeenCalled();
      expect(getBreedPage).not.toHaveBeenCalled();
      expect(element.shadowRoot.querySelector("lightning-spinner")).toBeNull();
    });

    it("opens the record page of the breed", async () => {
      const element = await createExplorer();

      pickRowAction(element, "navigate", getTable(element).data[0]);

      expect(NavigationMixin.lastPageReference).toEqual({
        type: "standard__recordPage",
        attributes: { recordId: "001", objectApiName: "Dog_Breed__c", actionName: "view" }
      });
    });

    it("tells the user when the call itself fails, and still reloads", async () => {
      createBreeds.mockRejectedValue({ body: { message: "No access to the Apex class." } });
      const element = await createExplorer();
      const toasts = listenForToasts(element);
      getBreedPage.mockClear();

      pickRowAction(element, "create", getTable(element).data[1]);
      await flushPromises();

      expect(toasts[0]).toMatchObject({ variant: "error", message: "No access to the Apex class." });
      expect(getBreedPage).toHaveBeenCalledTimes(1);
    });

    it("offers the right menu entries for each row", async () => {
      const element = await createExplorer();
      const actionColumn = getTable(element).columns.find((column) => column.type === "action");
      const offered = (row) => {
        let entries;
        actionColumn.typeAttributes.rowActions(row, (result) => {
          entries = result.map((entry) => entry.name);
        });
        return entries;
      };

      expect(offered({ inOrg: true })).toEqual(["navigate", "delete"]);
      expect(offered({ inOrg: false })).toEqual(["create"]);
    });

    it("ignores a second action while the first one is still running", async () => {
      // The first create does not answer until the test lets it
      let finishFirstCreate;
      createBreeds.mockImplementationOnce(
        () =>
          new Promise((resolve) => {
            finishFirstCreate = resolve;
          })
      );
      const element = await createExplorer();
      const beagle = getTable(element).data[1];

      pickRowAction(element, "create", beagle);
      await flushPromises();
      pickRowAction(element, "create", beagle);
      await flushPromises();

      expect(createBreeds).toHaveBeenCalledTimes(1);

      finishFirstCreate({ successCount: 1, failureCount: 0, errors: [] });
      await flushPromises();
      expect(createBreeds).toHaveBeenCalledTimes(1);
      expect(element.shadowRoot.querySelector("lightning-spinner")).toBeNull();
    });

    it("ignores a menu entry it does not know", async () => {
      const element = await createExplorer();
      getBreedPage.mockClear();

      pickRowAction(element, "archive", getTable(element).data[0]);
      await flushPromises();

      expect(createBreeds).not.toHaveBeenCalled();
      expect(deleteBreeds).not.toHaveBeenCalled();
      expect(getBreedPage).not.toHaveBeenCalled();
    });
  });

  describe("selected rows (bonus 1)", () => {
    // Ticks the rows with the given breed names, as the table does
    function tick(element, ...names) {
      const selectedRows = getTable(element).data.filter((row) => names.includes(row.name));
      getTable(element).dispatchEvent(new CustomEvent("rowselection", { detail: { selectedRows } }));
    }

    it("counts what each button will do and disables a button with nothing to do", async () => {
      const element = await createExplorer();
      expect(getButton(element, "Create selected").disabled).toBe(true);
      expect(getButton(element, "Delete selected").disabled).toBe(true);

      tick(element, "Akita", "Beagle");
      await flushPromises();

      // Akita is in the org (can be deleted), Beagle is not (can be created)
      expect(getButton(element, "Create selected").label).toBe("Create selected (1)");
      expect(getButton(element, "Delete selected").label).toBe("Delete selected (1)");
      expect(getButton(element, "Create selected").disabled).toBe(false);
    });

    it("creates only the ticked breeds that are not in the org", async () => {
      const element = await createExplorer();
      tick(element, "Akita", "Beagle");
      await flushPromises();

      getButton(element, "Create selected").click();
      await flushPromises();

      expect(createBreeds.mock.calls[0][0].breeds.map((row) => row.name)).toEqual(["Beagle"]);
    });

    it("deletes only the ticked breeds that are in the org, after one confirmation with the count", async () => {
      getBreedPage.mockResolvedValue(page([breed("Akita", "001"), breed("Boxer", "002"), breed("Collie")]));
      deleteBreeds.mockResolvedValue({ successCount: 2, failureCount: 0, errors: [] });
      const element = await createExplorer();
      const toasts = listenForToasts(element);
      tick(element, "Akita", "Boxer", "Collie");
      await flushPromises();
      expect(getButton(element, "Delete selected").label).toBe("Delete selected (2)");
      getBreedPage.mockClear();

      getButton(element, "Delete selected").click();
      await flushPromises();

      expect(LightningConfirm.open).toHaveBeenCalledTimes(1);
      expect(LightningConfirm.open.mock.calls[0][0]).toMatchObject({
        message: "Delete 2 breeds from the org?",
        label: "Delete breeds"
      });
      // Collie is not in the org, so it has no record to delete
      expect(deleteBreeds).toHaveBeenCalledWith({ recordIds: ["001", "002"] });
      expect(toasts[0]).toMatchObject({
        variant: "success",
        title: "2 breeds deleted",
        message: "Every selected breed was removed from the org."
      });
      expect(getBreedPage).toHaveBeenCalledTimes(1);
    });

    it("deletes nothing, and does not reload, when the bulk delete is cancelled", async () => {
      LightningConfirm.open = jest.fn().mockResolvedValue(false);
      const element = await createExplorer();
      tick(element, "Akita");
      await flushPromises();
      getBreedPage.mockClear();

      getButton(element, "Delete selected").click();
      await flushPromises();

      expect(deleteBreeds).not.toHaveBeenCalled();
      expect(getBreedPage).not.toHaveBeenCalled();
      // The selection is kept, so the user can try again
      expect(getButton(element, "Delete selected").label).toBe("Delete selected (1)");
    });

    it("reports a partial success as a warning with the counts", async () => {
      getBreedPage.mockResolvedValue(page([breed("A"), breed("B"), breed("C")]));
      createBreeds.mockResolvedValue({ successCount: 2, failureCount: 1, errors: ["C: bad data"] });
      const element = await createExplorer();
      const toasts = listenForToasts(element);
      tick(element, "A", "B", "C");
      await flushPromises();

      getButton(element, "Create selected").click();
      await flushPromises();

      expect(toasts[0]).toMatchObject({
        variant: "warning",
        title: "2 breeds created, 1 failed",
        message: "C: bad data"
      });
    });

    it("empties the selection when a new page is loaded", async () => {
      const element = await createExplorer();
      tick(element, "Beagle");
      await flushPromises();

      getFooter(element).dispatchEvent(new CustomEvent("gotopage", { detail: 2 }));
      await flushPromises();

      expect(getButton(element, "Create selected").label).toBe("Create selected (0)");
    });
  });
});
