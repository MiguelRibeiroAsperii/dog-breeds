/**
 * @description The data the Dog Breeds page and the Apex classes exchange: a table row, a page of rows and the
 * outcome of a create or delete. It holds no logic and depends on no other class, so every class can use it
 * without depending on the controller.
 */
public with sharing class DogBreedTypes {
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
}
