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
const getSearch = (element) => element.shadowRoot.querySelector("lightning-input");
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

// Types a search and presses Enter
async function search(element, text) {
  const input = getSearch(element);
  input.value = text;
  input.dispatchEvent(new CustomEvent("commit"));
  await flushPromises();
}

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
      await search(element, "retr");

      getFooter(element).dispatchEvent(new CustomEvent("gotopage", { detail: 2 }));
      await flushPromises();

      expect(getBreedPage).toHaveBeenLastCalledWith({ pageNumber: 2, sortDirection: "asc", searchTerm: "retr" });
    });
  });

  describe("search", () => {
    it("searches all breeds from page 1 with the trimmed text and tells how many match", async () => {
      const element = await createExplorer();
      getBreedPage.mockResolvedValueOnce(page([breed("Golden Retriever")], { lastPage: 1, totalRecords: 1 }));

      await search(element, "  gold retr ");

      expect(getBreedPage).toHaveBeenLastCalledWith({ pageNumber: 1, sortDirection: "asc", searchTerm: "gold retr" });
      expect(element.shadowRoot.textContent).toContain('1 breed matches "gold retr"');
    });

    it("does not repeat the request when the same text is searched again", async () => {
      const element = await createExplorer();
      await search(element, "akita");
      getBreedPage.mockClear();

      await search(element, "akita");

      expect(getBreedPage).not.toHaveBeenCalled();
    });

    it("keeps the search box and says so when nothing matches", async () => {
      const element = await createExplorer();
      getBreedPage.mockResolvedValueOnce(page([], { lastPage: 1, totalRecords: 0 }));

      await search(element, "zzz");

      expect(getSearch(element)).not.toBeNull();
      expect(element.shadowRoot.textContent).toContain("No breed matches your search.");
    });

    it("goes back to the previous search when the new one fails", async () => {
      const element = await createExplorer();
      getBreedPage.mockRejectedValueOnce({ body: { message: "Down." } });

      await search(element, "akita");

      // The text of the failed search is not applied: the total line shows the situation of the rows on screen
      expect(element.shadowRoot.textContent).toContain("25 breeds available from the Dog API");
      expect(getSearch(element).value).toBe("");
    });

    it("ends the search when the box is emptied", async () => {
      const element = await createExplorer();
      await search(element, "akita");
      getBreedPage.mockClear();

      const input = getSearch(element);
      input.value = "";
      input.dispatchEvent(new CustomEvent("change"));
      await flushPromises();

      expect(getBreedPage).toHaveBeenCalledWith({ pageNumber: 1, sortDirection: "asc", searchTerm: "" });
    });

    it("waits for Enter while the text is being typed", async () => {
      const element = await createExplorer();
      getBreedPage.mockClear();

      const input = getSearch(element);
      input.value = "ak";
      input.dispatchEvent(new CustomEvent("change"));
      await flushPromises();

      expect(getBreedPage).not.toHaveBeenCalled();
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
