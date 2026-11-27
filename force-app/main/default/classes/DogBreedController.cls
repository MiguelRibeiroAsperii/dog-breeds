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

  // ---- Dog API response shapes ----
  // These classes mirror the JSON from the API so JSON.deserialize can fill them in one call.
  // They are private: only the parser sees them, the component never receives them.
  // Property names must match the JSON keys exactly. Keys that are not declared here are ignored.

  // The whole response: the breeds of one page and the paging block
  private class ApiResponse {
    // One entry per breed on the requested page
    public List<ApiBreed> data;
    // Paging information for the current page
    public ApiMeta meta;
  }

  // One breed as the API sends it
  private class ApiBreed {
    // The API's own id for the breed, saved as External_Id__c
    public String id;
    // Everything else about the breed sits inside "attributes"
    public ApiAttributes attributes;
  }

  // The breed details we use; the API sends many more that we skip
  private class ApiAttributes {
    // Becomes the record name
    public String name;
    // Becomes Description__c
    public String description;
    // Lifespan range in years; the middle value is saved
    public ApiRange life;
    // Male weight range in kilograms; the middle value is saved
    public ApiRange male_weight;
    // Female weight range in kilograms; the middle value is saved
    public ApiRange female_weight;
    // Can be missing, which we treat as false
    public Boolean hypoallergenic;
    // Where the breed comes from; can be missing
    public ApiOrigin origin;
  }

  // A minimum and maximum pair, used for lifespan and weights
  private class ApiRange {
    public Decimal min;
    public Decimal max;
  }

  // Only the country is kept from the origin details
  private class ApiOrigin {
    public String country;
  }

  // Wrapper that holds the paging block
  private class ApiMeta {
    public ApiPagination pagination;
  }

  // Paging numbers; next and last are missing on the last page, so they can be null
  private class ApiPagination {
    // The page we asked for
    public Integer current;
    // The following page, or null on the last page
    public Integer next;
    // The final page, or null when we are already on it
    public Integer last;
    // How many breeds the API has in total
    public Integer records;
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

  // Creates an exception that carries a readable message, so the component can show the root cause to the user
  @TestVisible
  private static AuraHandledException buildException(String message) {
    // The message passed here is the text the browser receives
    AuraHandledException error = new AuraHandledException(message);

    // Without this, Apex's getMessage() returns a generic text instead of our message, therefore the component cannot show the cause to the user
    error.setMessage(message);
    return error;
  }

  // Turns the Dog API's JSON text into the page the component displays
  @TestVisible
  private static BreedPage parse(String body) {
    // One call fills the whole structure; keys we did not declare in the Api classes are skipped
    ApiResponse response = (ApiResponse) JSON.deserialize(body, ApiResponse.class);
    BreedPage page = new BreedPage();

    // Read the paging block, if the API sent one
    ApiPagination paging = response.meta?.pagination;
    if (paging != null) {
      page.currentPage = paging.current;
      // Missing on the last page, which is exactly what we want: no next page
      page.nextPage = paging.next;
      // The API leaves "last" out on the last page, so the current page is the last one
      page.lastPage = paging.last ?? paging.current;
      page.totalRecords = paging.records;
    }

    // Response without a data list
    if (response.data == null) {
      return page;
    }

    // Convert each API breed into a flat row for the table
    for (ApiBreed item : response.data) {
      ApiAttributes attributes = item.attributes;
      BreedRow row = new BreedRow();
      row.externalId = item.id;

      // "?." returns null instead of failing when a part of the breed is missing
      row.name = attributes?.name;

      row.description = attributes?.description;

      // Lifespan in whole years, weights with one decimal; null when the range is missing
      row.averageLifespan = midpoint(attributes?.life?.min, attributes?.life?.max, 0);

      row.maleAverageWeight = midpoint(attributes?.male_weight?.min, attributes?.male_weight?.max, 1);

      row.femaleAverageWeight = midpoint(attributes?.female_weight?.min, attributes?.female_weight?.max, 1);

      // A checkbox cannot be null, so a missing value counts as false
      row.hypoallergenic = attributes?.hypoallergenic == true;

      row.originCountry = attributes?.origin?.country;

      page.breeds.add(row);
    }
    return page;
  }
}
