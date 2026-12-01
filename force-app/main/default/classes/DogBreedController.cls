/**
 * @description Server side of the Dog Breeds page: the only class the component calls. It stays thin on purpose. It
 * hands the Dog API work to DogApiClient, the sorting and paging to DogBreedPageLoader and everything that touches
 * records to DogBreedRepository. The data it sends and receives is defined in DogBreedTypes.
 */
public with sharing class DogBreedController {
  /**
   * @description Fetches one page of breeds from the Dog API, sorted by breed name and filtered by the search if there
   * is one, and marks which of them already exist in the org.
   * @param pageNumber The page to load; a missing or non-positive value loads page 1.
   * @param sortDirection "asc" to list the breeds from A to Z or "desc" from Z to A; a missing value means A to Z.
   * @param searchTerm The words to look for in the names of all the breeds; a missing or blank value means no search.
   * @return The page of breeds with its paging information.
   */
  @AuraEnabled
  public static DogBreedTypes.BreedPage getBreedPage(Integer pageNumber, String sortDirection, String searchTerm) {
    // The loader gets the page in the right order and with the right breeds, whatever that takes
    DogBreedTypes.BreedPage page = DogBreedPageLoader.load(pageNumber, sortDirection, searchTerm);

    // Fill the record id of the breeds that already exist in the org
    DogBreedRepository.markExistingBreeds(page);
    return page;
  }

  /**
   * @description Creates Dog Breed records from table rows. A row that fails does not stop the others.
   * @param breeds The rows to create.
   * @return How many rows were created, how many failed, and the reason for each failure.
   */
  @AuraEnabled
  public static DogBreedTypes.ActionResult createBreeds(List<DogBreedTypes.BreedRow> breeds) {
    return DogBreedRepository.createBreeds(breeds);
  }

  /**
   * @description Deletes Dog Breed records. Only Dog Breed records can be deleted, whatever ids are sent.
   * A record that fails does not stop the others.
   * @param recordIds The ids of the records to delete.
   * @return How many records were deleted, how many failed, and the reason for each failure.
   */
  @AuraEnabled
  public static DogBreedTypes.ActionResult deleteBreeds(List<Id> recordIds) {
    return DogBreedRepository.deleteBreeds(recordIds);
  }
}
