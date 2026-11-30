import { createElement } from "lwc";
import DogBreedPagination from "c/dogBreedPagination";

// Lets pending promises and the re-render that follows them finish
const flushPromises = () => Promise.resolve();

// Builds the footer on the page, with the values the parent would pass
function createFooter({ currentPage = 1, lastPage = 5, isLoading = false } = {}) {
  const element = createElement("c-dog-breed-pagination", { is: DogBreedPagination });
  element.currentPage = currentPage;
  element.lastPage = lastPage;
  element.isLoading = isLoading;
  document.body.appendChild(element);
  return element;
}

// The two navigation buttons, in the order they appear
function getButtons(element) {
  const buttons = element.shadowRoot.querySelectorAll("lightning-button");
  return { previous: buttons[0], next: buttons[1] };
}

// The page number field
function getPageInput(element) {
  return element.shadowRoot.querySelector("lightning-input");
}

// Types a value in the field and presses a key in it
function pressKey(input, value, key) {
  input.value = value;
  const event = new CustomEvent("keyup");
  event.key = key;
  input.dispatchEvent(event);
}

describe("c-dog-breed-pagination", () => {
  afterEach(() => {
    // The DOM is shared by all the tests, so each one leaves it empty
    while (document.body.firstChild) {
      document.body.removeChild(document.body.firstChild);
    }
  });

  it("disables Previous on the first page", () => {
    const { previous, next } = getButtons(createFooter({ currentPage: 1, lastPage: 5 }));
    expect(previous.disabled).toBe(true);
    expect(next.disabled).toBe(false);
  });

  it("disables Next on the last page", () => {
    const { previous, next } = getButtons(createFooter({ currentPage: 5, lastPage: 5 }));
    expect(previous.disabled).toBe(false);
    expect(next.disabled).toBe(true);
  });

  it("disables both buttons and the field while a request is running", () => {
    const element = createFooter({ currentPage: 3, isLoading: true });
    const { previous, next } = getButtons(element);
    expect(previous.disabled).toBe(true);
    expect(next.disabled).toBe(true);
    expect(getPageInput(element).disabled).toBe(true);
  });

  it("asks for the previous and the next page", () => {
    const element = createFooter({ currentPage: 3 });
    const handler = jest.fn();
    element.addEventListener("gotopage", handler);
    const { previous, next } = getButtons(element);

    previous.click();
    next.click();

    expect(handler.mock.calls.map((call) => call[0].detail)).toEqual([2, 4]);
  });

  it("shows the position", () => {
    const element = createFooter({ currentPage: 3, lastPage: 29 });
    expect(element.shadowRoot.textContent).toContain("of 29");
    expect(getPageInput(element).value).toBe(3);
  });

  it("jumps to the typed page when Enter is pressed", () => {
    const element = createFooter({ currentPage: 1, lastPage: 29 });
    const handler = jest.fn();
    element.addEventListener("gotopage", handler);

    pressKey(getPageInput(element), "21", "Enter");

    expect(handler).toHaveBeenCalledTimes(1);
    expect(handler.mock.calls[0][0].detail).toBe(21);
  });

  it("does not load anything while the user is only typing", () => {
    const element = createFooter({ currentPage: 1, lastPage: 29 });
    const handler = jest.fn();
    element.addEventListener("gotopage", handler);

    // Typing "21" must not load page 2 on the way
    pressKey(getPageInput(element), "2", "2");

    expect(handler).not.toHaveBeenCalled();
  });

  it("does not repeat the request for the page already on screen", () => {
    const element = createFooter({ currentPage: 4, lastPage: 29 });
    const handler = jest.fn();
    element.addEventListener("gotopage", handler);

    pressKey(getPageInput(element), "4", "Enter");

    expect(handler).not.toHaveBeenCalled();
  });

  it.each([["0"], ["30"], ["-1"], ["2.5"], [""]])("rejects the page %p with a message", async (typed) => {
    const element = createFooter({ currentPage: 1, lastPage: 29 });
    const handler = jest.fn();
    element.addEventListener("gotopage", handler);

    pressKey(getPageInput(element), typed, "Enter");
    await flushPromises();

    expect(handler).not.toHaveBeenCalled();
    const alert = element.shadowRoot.querySelector('[role="alert"]');
    expect(alert.textContent).toContain("1 to 29");
  });

  it("removes the message when the user edits the field again", async () => {
    const element = createFooter({ currentPage: 1, lastPage: 29 });
    pressKey(getPageInput(element), "99", "Enter");
    await flushPromises();
    expect(element.shadowRoot.querySelector('[role="alert"]')).not.toBeNull();

    pressKey(getPageInput(element), "9", "Backspace");
    await flushPromises();

    expect(element.shadowRoot.querySelector('[role="alert"]')).toBeNull();
  });

  it("keeps what the user typed while the message comes and goes", async () => {
    const element = createFooter({ currentPage: 1, lastPage: 29 });
    const input = getPageInput(element);

    // The message appears: the wrong number stays in the field, so the user can see and fix it
    pressKey(input, "99", "Enter");
    await flushPromises();
    expect(input.value).toBe("99");

    // The message goes away on the next key: the number being typed must not be replaced
    pressKey(input, "9", "Backspace");
    await flushPromises();
    expect(input.value).toBe("9");
  });

  it("puts the current page back after a request that did not change the page", async () => {
    const element = createFooter({ currentPage: 1, lastPage: 29 });
    const input = getPageInput(element);
    pressKey(input, "21", "Enter");

    // The parent starts loading page 21, and the request fails: the page on screen is still 1
    element.isLoading = true;
    await flushPromises();
    element.isLoading = false;
    await flushPromises();

    expect(input.value).toBe(1);
  });

  it("shows the new page after a request that changed it", async () => {
    const element = createFooter({ currentPage: 1, lastPage: 29 });
    const input = getPageInput(element);
    pressKey(input, "21", "Enter");

    element.isLoading = true;
    await flushPromises();
    element.currentPage = 21;
    element.isLoading = false;
    await flushPromises();

    expect(input.value).toBe(21);
  });

  it("puts the current page back when the field loses focus", () => {
    const element = createFooter({ currentPage: 7, lastPage: 29 });
    const input = getPageInput(element);
    input.value = "15";

    input.dispatchEvent(new CustomEvent("blur"));

    expect(input.value).toBe(7);
  });
});
