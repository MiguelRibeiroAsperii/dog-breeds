import { getErrorMessage, matchesSearch, showToast } from "c/dogBreedUtils";

// Tests of the helpers shared by the Dog Breeds components
describe("c-dog-breed-utils", () => {
  describe("getErrorMessage", () => {
    it("reads the message of an error raised by Apex", () => {
      // Apex errors carry their text in body.message
      expect(getErrorMessage({ body: { message: "Could not reach the Dog API." } })).toBe(
        "Could not reach the Dog API."
      );
    });

    it("reads the message of a JavaScript error", () => {
      expect(getErrorMessage(new Error("Boom"))).toBe("Boom");
    });

    it("falls back to a generic text when nothing is known", () => {
      expect(getErrorMessage(undefined)).toBe("Unexpected error.");
      expect(getErrorMessage({})).toBe("Unexpected error.");
    });
  });

  describe("showToast", () => {
    it("raises a toast event with the variant, title and message", () => {
      // Any object that can dispatch events stands in for the component
      const component = new EventTarget();
      const handler = jest.fn();
      component.addEventListener("lightning__showtoast", handler);

      showToast(component, "success", "Done", "It worked.");

      expect(handler).toHaveBeenCalledTimes(1);
      expect(handler.mock.calls[0][0].detail).toEqual({ variant: "success", title: "Done", message: "It worked." });
    });
  });

  describe("matchesSearch", () => {
    it("needs every word, in any order and with any capitals, as part of the name", () => {
      expect(matchesSearch("Golden Retriever", "  GOLD retr ")).toBe(true);
      expect(matchesSearch("Golden Retriever", "retr gold")).toBe(true);
      expect(matchesSearch("Golden Retriever", "gold terrier")).toBe(false);
    });

    it("matches every name when there is nothing to look for", () => {
      expect(matchesSearch("Akita", "")).toBe(true);
      expect(matchesSearch("Akita", "   ")).toBe(true);
      expect(matchesSearch("Akita", undefined)).toBe(true);
    });

    it("never matches a breed without a name", () => {
      expect(matchesSearch(undefined, "a")).toBe(false);
      expect(matchesSearch(null, "null")).toBe(false);
    });
  });
});
