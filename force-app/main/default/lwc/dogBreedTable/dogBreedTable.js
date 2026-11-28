import LightningDatatable from "lightning/datatable";
// The layout of the description cell; it must sit in the same folder as this file
import breedDescriptionTemplate from "./breedDescription.html";

// A lightning-datatable that also knows the custom column types of this project.
// The standard table wraps long text with automatic hyphenation (it splits words such as "origi-nally"),
// and it cannot be switched off from outside, so the description column gets a layout of its own.
export default class DogBreedTable extends LightningDatatable {
  // The custom types, by the name a column uses in its "type" property
  static customTypes = {
    breedDescription: {
      // The layout defined in breedDescription.html
      template: breedDescriptionTemplate,
      // Same padding and alignment as the standard column types, so the table keeps a uniform look
      standardCellLayout: true,
      // This type needs no extra attributes: the text comes from the column's fieldName
      typeAttributes: []
    }
  };
}
