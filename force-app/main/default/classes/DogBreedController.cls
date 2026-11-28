/**
 * @description Server side of the Dog Breeds page: the only class the component calls. It stays thin on purpose. It
 * hands the Dog API work to DogApiClient, the sorting and paging to DogBreedPageLoader and everything that touches
 * records to DogBreedRepository, and it defines the classes that carry data to the component.
 */
public with sharing class DogBreedController {
  /**
   * @description One table row as the component sees it. It is public so the component can receive it. The
   * component also sends rows back (to create records), and Salesforce only fills the fields of a class it receives
   * when each one has @AuraEnabled and a getter and setter; without them the rows arrive empty.
   */
  public class BreedRow {
    /**
     * @description The API's UUID for this breed; the key that matches a row to its record in the org
     */
    @AuraEnabled
    public String externalId { get; set; }

    /**
     * @description The breed name; saved in the object's standard Name field
     */
    @AuraEnabled
    public String name { get; set; }

    /**
     * @description Free-text description
     */
    @AuraEnabled
    public String description { get; set; }

    /**
     * @description Midpoint of the API's life range, in whole years
     */
    @AuraEnabled
    public Decimal averageLifespan { get; set; }

    /**
     * @description Midpoint of the male weight range, in kg
     */
    @AuraEnabled
    public Decimal maleAverageWeight { get; set; }

    /**
     * @description Midpoint of the female weight range, in kg
     */
    @AuraEnabled
    public Decimal femaleAverageWeight { get; set; }

    /**
     * @description true if the API says the breed is hypoallergenic. The analyzer reads the Boolean setter as a Boolean
     * method parameter, but Aura cannot fill the field without the setter, so that rule is switched off for this one
     * property.
     */
    @SuppressWarnings('PMD.AvoidBooleanMethodParameters')
    @AuraEnabled
    public Boolean hypoallergenic { get; set; }

    /**
     * @description Country the breed comes from (origin.country in the API)
     */
    @AuraEnabled
    public String originCountry { get; set; }

    /**
     * @description Salesforce record id when the breed already exists in the org, otherwise null
     */
    @AuraEnabled
    public Id recordId { get; set; }
  }

  /**
   * @description One page of results plus the paging information the footer buttons use.
   */
  public class BreedPage {
    // The rows; starts as an empty list so it is never null
    @AuraEnabled
    public List<BreedRow> breeds = new List<BreedRow>();

    // The page number we are on
    @AuraEnabled
    public Integer currentPage;

    // The next page number, or null on the last page
    @AuraEnabled
    public Integer nextPage;

    // The number of the last page
    @AuraEnabled
    public Integer lastPage;

    // Total number of breeds across all pages
    @AuraEnabled
    public Integer totalRecords;
  }

  /**
   * @description What a create or delete action reports back to the component.
   */
  public class ActionResult {
    // How many records were processed successfully
    @AuraEnabled
    public Integer successCount = 0;

    // How many records failed
    @AuraEnabled
    public Integer failureCount = 0;

    // The error messages of the failed records
    @AuraEnabled
    public List<String> errors = new List<String>();
  }

  /**
   * @description Fetches one page of breeds from the Dog API, sorted by breed name and filtered by the search if there
   * is one, and marks which of them already exist in the org.
   * @param pageNumber The page to load; a missing or non-positive value loads page 1.
   * @param sortDirection "asc" to list the breeds from A to Z or "desc" from Z to A; a missing value means A to Z.
   * @param searchTerm The words to look for in the names of all the breeds; a missing or blank value means no search.
   * @return The page of breeds with its paging information.
   */
  @AuraEnabled
  public static BreedPage getBreedPage(Integer pageNumber, String sortDirection, String searchTerm) {
    // The loader gets the page in the right order and with the right breeds, whatever that takes
    BreedPage page = DogBreedPageLoader.load(pageNumber, sortDirection, searchTerm);

    // Fill the record id of the breeds that already exist in the org
    DogBreedRepository.markExistingBreeds(page);
    return page;
  }

  /**
   * @description Finds which of the given Dog API ids already exist as Dog Breed records.
   * @param externalIds The Dog API ids to look up.
   * @return A map from Dog API id to Salesforce record id, holding only the ids that exist.
   */
  @AuraEnabled
  public static Map<String, Id> getExistingRecordIds(List<String> externalIds) {
    // A set drops duplicates and is what the query needs; a missing list counts as an empty one
    return DogBreedRepository.findExisting(externalIds == null ? new Set<String>() : new Set<String>(externalIds));
  }

  /**
   * @description Creates Dog Breed records from table rows. A row that fails does not stop the others.
   * @param breeds The rows to create.
   * @return How many rows were created, how many failed, and the reason for each failure.
   */
  @AuraEnabled
  public static ActionResult createBreeds(List<BreedRow> breeds) {
    return DogBreedRepository.createBreeds(breeds);
  }

  /**
   * @description Deletes Dog Breed records. Only Dog Breed records can be deleted, whatever ids are sent.
   * A record that fails does not stop the others.
   * @param recordIds The ids of the records to delete.
   * @return How many records were deleted, how many failed, and the reason for each failure.
   */
  @AuraEnabled
  public static ActionResult deleteBreeds(List<Id> recordIds) {
    return DogBreedRepository.deleteBreeds(recordIds);
  }
}
