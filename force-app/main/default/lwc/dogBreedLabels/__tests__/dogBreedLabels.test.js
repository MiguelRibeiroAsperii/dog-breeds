import { formatLabel, LABELS } from "c/dogBreedLabels";
const fs = require("fs");
const path = require("path");

// The names of the page's Custom Labels in the file that is deployed: the "DogBreeds" category. The messages Apex
// sends are in the "DogBreedsApex" category and are not imported by the components.
function labelNamesInMetadata() {
  // From this folder (lwc/dogBreedLabels/__tests__) up to force-app/main/default, then into labels
  const file = path.join(__dirname, "..", "..", "..", "labels", "CustomLabels.labels-meta.xml");
  const labels = [...fs.readFileSync(file, "utf8").matchAll(/<labels>([\s\S]*?)<\/labels>/g)].map((match) => match[1]);
  return labels
    .filter((label) => label.includes("<categories>DogBreeds</categories>"))
    .map((label) => label.match(/<fullName>([^<]+)<\/fullName>/)[1]);
}

describe("c-dog-breed-labels", () => {
  describe("formatLabel", () => {
    it("puts the values into the numbered placeholders", () => {
      expect(formatLabel('{0} of {1} on this page match "{2}"', 2, "10 breeds", "akita")).toBe(
        '2 of 10 breeds on this page match "akita"'
      );
    });

    it("fills a placeholder used twice, and leaves one without a value as it is", () => {
      expect(formatLabel("{0} and {0}, then {1}", "a")).toBe("a and a, then {1}");
    });

    it("writes numbers, including zero, as text", () => {
      expect(formatLabel("Delete selected ({0})", 0)).toBe("Delete selected (0)");
    });
  });

  describe("LABELS", () => {
    it("holds every Custom Label of the project, and nothing else", () => {
      const names = labelNamesInMetadata();
      expect(Object.keys(LABELS)).toHaveLength(names.length);
      // A short name is the label name without its "DogBreeds_" prefix, starting with a small letter
      const shortNames = names.map((name) => name.replace(/^DogBreeds_(.)/, (prefix, first) => first.toLowerCase()));
      expect(Object.keys(LABELS).sort()).toEqual(shortNames.sort());
    });

    it("gives the real texts, not the label names", () => {
      expect(LABELS.tryAgain).toBe("Try again");
      expect(LABELS.searchMatchesOne).toBe('{0} matches "{1}"');
      Object.values(LABELS).forEach((text) => expect(text).not.toMatch(/^c\./));
    });

    it("cannot be changed by a component", () => {
      expect(Object.isFrozen(LABELS)).toBe(true);
    });
  });
});
