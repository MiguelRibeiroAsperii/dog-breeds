public with sharing class DogBreedController {
  // Named Credential alias plus the resource path; the real host and any authentication live in Setup
  private static final String ENDPOINT = 'callout:Dog_API/breeds';
  // How many breeds we ask the API for per page
  private static final Integer PAGE_SIZE = 10;

  // How long to wait for the API, in milliseconds: 20 seconds (the default is 10); after that we fail with a clear error
  private static final Integer TIMEOUT_MS = 20000;

  // One table row as the component sees it; "public class" so LWC can receive it
  public class BreedRow {
    // The API's UUID for this breed; the key that matches a row to its record in the org
    @AuraEnabled
    public String externalId;

    // The breed name; saved in the object's standard Name field
    @AuraEnabled
    public String name;

    // Free-text description
    @AuraEnabled
    public String description;

    // Midpoint of the API's life range, in whole years
    @AuraEnabled
    public Decimal averageLifespan;

    // Midpoint of the male weight range, in kg
    @AuraEnabled
    public Decimal maleAverageWeight;

    // Midpoint of the female weight range, in kg
    @AuraEnabled
    public Decimal femaleAverageWeight;

    // true if the API says the breed is hypoallergenic
    @AuraEnabled
    public Boolean hypoallergenic;

    // Country the breed comes from (origin.country in the API)
    @AuraEnabled
    public String originCountry;

    // Salesforce record id when the breed already exists in the org, otherwise null
    @AuraEnabled
    public Id recordId;
  }

  // One page of results plus the paging information the footer buttons use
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

  // What a create or delete action reports back to the component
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

  // Callable from the component: fetches one page of breeds from the Dog API and marks which ones already exist in the org
  @AuraEnabled
  public static BreedPage getBreedPage(Integer pageNumber) {
    return null;
  }

  // Callable from the component: returns {API id -> record id} for the given API ids that exist in the org
  @AuraEnabled
  public static Map<String, Id> getExistingRecordIds(List<String> externalIds) {
    return null;
  }

  // Callable from the component: creates one or many records from table rows and reports how many worked
  @AuraEnabled
  public static ActionResult createBreeds(List<BreedRow> breeds) {
    return null;
  }

  // Callable from the component: deletes one or many records and reports how many worked
  @AuraEnabled
  public static ActionResult deleteBreeds(List<Id> recordIds) {
    return null;
  }

  // Looks up which API ids already exist as records; returns {API id -> record id}
  private static Map<String, Id> findExisting(Set<String> externalIds) {
    return null;
  }

  // Returns the midpoint of two values rounded to "decimalDigits" decimals, or null if either value is missing
  @TestVisible
  private static Decimal midpoint(Decimal low, Decimal high, Integer decimalDigits) {
    // We need both min and max to calculate the midpoint; if either is null, return null.
    if (low == null || high == null) {
      return null;
    }
    return ((low + high) / 2).setScale(decimalDigits, RoundingMode.HALF_UP);
  }
  // onverts a JSON value to a Decimal; null stays null
  @TestVisible
  private static Decimal toDecimal(Object value) {
    // Go via text because a JSON number arrives as Integer, Long or Decimal depending on its size
    return value == null ? null : Decimal.valueOf(String.valueOf(value));
  }

  // Cconverts a JSON value to an Integer; null stays null (for example "next" on the last page)
  @TestVisible
  private static Integer toInteger(Object value) {
    // Go via text because a JSON number arrives as Integer, Long or Decimal depending on its size
    return value == null ? null : Integer.valueOf(String.valueOf(value));
  }

  // Creates an exception that carries a readable message, so the component can show the root cause to the user
  @TestVisible
  private static AuraHandledException buildException(String message) {
    // The message passed here is the text the browser receives
    AuraHandledException error = new AuraHandledException(message);

    // Without this, Apex's getMessage() returns a generic text instead of our message, therefore the component cannot show the cause to the user
    error.setMessage(message);
    return error;
  }
}
