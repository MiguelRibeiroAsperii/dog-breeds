import LightningDatatable from "lightning/datatable";
import breedDescriptionTemplate from "./breedDescription.html";

// The standard table wraps long text with automatic hyphenation (it splits words such as "origi-nally"),
// and it cannot be switched off from outside, so the description column gets a layout of its own.
export default class DogBreedTable extends LightningDatatable {
  static customTypes = {
    breedDescription: {
      template: breedDescriptionTemplate,
      standardCellLayout: true,
      typeAttributes: []
    }
  };
}
