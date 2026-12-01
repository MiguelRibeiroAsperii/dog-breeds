// Gives the Jest tests the real texts of the Custom Labels. Without this, an import of
// "@salesforce/label/c.DogBreeds_TryAgain" gives only its name in Jest, and the tests could not check what the user
// reads. The values come from the same file that is deployed, so a test checks the text the org really shows.
const fs = require("fs");
const path = require("path");

const LABELS_FILE = path.join(
  __dirname,
  "..",
  "force-app",
  "main",
  "default",
  "labels",
  "CustomLabels.labels-meta.xml"
);

// The five characters XML escapes in a value
function unescapeXml(text) {
  return text
    .replace(/&lt;/g, "<")
    .replace(/&gt;/g, ">")
    .replace(/&quot;/g, '"')
    .replace(/&apos;/g, "'")
    .replace(/&amp;/g, "&");
}

const xml = fs.readFileSync(LABELS_FILE, "utf8");
const labelPattern = /<labels>[\s\S]*?<fullName>([^<]+)<\/fullName>[\s\S]*?<value>([^<]*)<\/value>[\s\S]*?<\/labels>/g;

for (const [, name, value] of xml.matchAll(labelPattern)) {
  const text = unescapeXml(value);
  // A virtual module per label, exactly as Salesforce serves it: the default export is the text
  jest.doMock(`@salesforce/label/c.${name}`, () => ({ default: text }), { virtual: true });
}
