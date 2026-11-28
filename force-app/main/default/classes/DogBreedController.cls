/**
 * @description Server side of the Dog Breeds page. It reads breeds from the Dog API, marks which ones already exist
 * in the org, and creates or deletes breed records for the component. Everything runs in user mode, so the running
 * user's permissions always apply.
 */
public with sharing class DogBreedController {
  // Named Credential alias plus the resource path; the real host and any authentication live in Setup
  private static final String ENDPOINT = 'callout:Dog_API/breeds';
  // How many breeds we ask the API for per page
  private static final Integer PAGE_SIZE = 10;

  // How long to wait for the API, in milliseconds: 20 seconds (the default is 10); after that we fail with a clear error
  private static final Integer TIMEOUT_MS = 20000;

  /**
   * @description One table row as the component sees it. It is public so the component can receive it.
   */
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

  // The breed details we use; the API sends many more that we skip.
  // male_weight and female_weight break the camelCase rule on purpose: they must match the JSON keys exactly.
  @SuppressWarnings('PMD.FieldNamingConventions')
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

  /**
   * @description Fetches one page of breeds from the Dog API, sorted by breed name, and marks which of them already
   * exist in the org. The API sends the breeds from A to Z, so ascending is its own order; descending is cut from the
   * end of that list and reversed, which needs at most three callouts instead of reading every page.
   * @param pageNumber The page to load; a missing or non-positive value loads page 1.
   * @param descending true to list the breeds from Z to A; false or missing lists them from A to Z.
   * @return The page of breeds with its paging information.
   */
  @AuraEnabled
  public static BreedPage getBreedPage(Integer pageNumber, Boolean descending) {
    // Page numbers start at 1; anything missing or lower falls back to the first page
    Integer requestedPage = (pageNumber == null || pageNumber < 1) ? 1 : pageNumber;

    // A to Z is the order of the API itself; Z to A is built from the end of that list
    BreedPage page = descending == true ? loadDescendingPage(requestedPage) : loadApiPage(requestedPage);

    // Fill the record id of the breeds that already exist in the org
    markExistingBreeds(page);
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
    return findExisting(externalIds == null ? new Set<String>() : new Set<String>(externalIds));
  }

  /**
   * @description Creates Dog Breed records from table rows. A row that fails does not stop the others.
   * @param breeds The rows to create.
   * @return How many rows were created, how many failed, and the reason for each failure.
   */
  @AuraEnabled
  public static ActionResult createBreeds(List<BreedRow> breeds) {
    ActionResult result = new ActionResult();

    // Nothing to create
    if (breeds == null || breeds.isEmpty()) {
      return result;
    }

    // Build one record per valid row; text longer than its field is shortened (with "...") instead of failing the row.
    // sentRows holds the rows that are really inserted, in the same order as records, to match each result to its row
    List<Dog_Breed__c> records = new List<Dog_Breed__c>();
    List<BreedRow> sentRows = new List<BreedRow>();
    for (BreedRow row : breeds) {
      // The object does not make the name mandatory, so Salesforce would save a nameless record: reject it here
      if (String.isBlank(row.name)) {
        result.failureCount++;
        result.errors.add(describeFailure(row.name, 'the name is required'));
        continue;
      }
      sentRows.add(row);
      records.add(
        new Dog_Breed__c(
          Name = row.name?.abbreviate(80),
          External_Id__c = row.externalId,
          Description__c = row.description?.abbreviate(5000),
          Average_Lifespan__c = row.averageLifespan,
          Male_Average_Weight__c = row.maleAverageWeight,
          Female_Average_Weight__c = row.femaleAverageWeight,
          Hypoallergenic__c = row.hypoallergenic == true,
          Origin__c = row.originCountry?.abbreviate(80)
        )
      );
    }

    // allOrNone is false so one bad row does not stop the others; USER_MODE applies the user's permissions
    List<Database.SaveResult> saveResults = Database.insert(records, false, AccessLevel.USER_MODE);

    // The results come back in the same order as the records, so the index tells us which sent row each result belongs to
    for (Integer i = 0; i < saveResults.size(); i++) {
      if (saveResults[i].isSuccess()) {
        result.successCount++;
      } else {
        result.failureCount++;
        result.errors.add(describeFailure(sentRows[i].name, saveResults[i].getErrors()[0]));
      }
    }
    return result;
  }

  /**
   * @description Deletes Dog Breed records. Only Dog Breed records can be deleted, whatever ids are sent.
   * A record that fails does not stop the others. Errors are logged at ERROR level so support can see the technical
   * cause behind the friendly message.
   * @param recordIds The ids of the records to delete.
   * @return How many records were deleted, how many failed, and the reason for each failure.
   */
  @AuraEnabled
  @SuppressWarnings('PMD.AvoidDebugStatements')
  public static ActionResult deleteBreeds(List<Id> recordIds) {
    ActionResult result = new ActionResult();

    // Nothing to delete
    if (recordIds == null || recordIds.isEmpty()) {
      return result;
    }

    // Query first so only Dog Breed records can ever be deleted: an Id of another object matches nothing here,
    // and so does an Id that no longer exists
    List<Dog_Breed__c> records;
    try {
      records = [SELECT Id, Name FROM Dog_Breed__c WHERE Id IN :recordIds WITH USER_MODE];
    } catch (QueryException error) {
      System.debug(LoggingLevel.ERROR, 'Dog Breed lookup before delete failed: ' + error.getMessage());
      throw buildException('You do not have permission to delete Dog Breed records.');
    }

    // allOrNone is false so one record that cannot be deleted does not stop the others;
    // USER_MODE applies the user's permissions
    List<Database.DeleteResult> deleteResults = Database.delete(records, false, AccessLevel.USER_MODE);

    // The results come back in the same order as the records, so the index tells us which record each result belongs to
    for (Integer i = 0; i < deleteResults.size(); i++) {
      if (deleteResults[i].isSuccess()) {
        result.successCount++;
      } else {
        result.failureCount++;
        result.errors.add(describeFailure(records[i].Name, deleteResults[i].getErrors()[0]));
      }
    }
    return result;
  }

  // Reads one page from the Dog API and converts it into rows; a body we cannot read is reported instead of crashing.
  // Errors are logged at ERROR level so support can see the technical cause behind the friendly message
  @SuppressWarnings('PMD.AvoidDebugStatements')
  private static BreedPage loadApiPage(Integer apiPage) {
    // Ask the API for the page
    String body = fetchPageBody(apiPage);

    // Convert the JSON
    try {
      return parse(body);
    } catch (JSONException error) {
      System.debug(LoggingLevel.ERROR, 'Dog API response could not be parsed: ' + error.getMessage());
      throw buildException('The Dog API sent a response we could not read.');
    }
  }

  // Builds one page of the list read from Z to A. The API only sends the list from A to Z, so the page is cut out of
  // the end of that list and reversed. The breeds we want sit on at most two API pages, so three callouts are enough:
  // one to learn how many breeds there are, and the pages that hold the wanted breeds.
  private static BreedPage loadDescendingPage(Integer pageNumber) {
    // The first API page is read to learn the total; it is reused below if it also holds wanted breeds
    BreedPage firstApiPage = loadApiPage(1);
    Integer total = firstApiPage.totalRecords;
    if (total == null) {
      throw buildException('The Dog API did not say how many breeds it has, so the list cannot be sorted Z to A.');
    }

    // The page we build carries the same paging numbers as an API page, worked out here
    BreedPage page = new BreedPage();
    page.currentPage = pageNumber;
    page.totalRecords = total;
    page.lastPage = divide(total, PAGE_SIZE, RoundingMode.CEILING);
    page.nextPage = pageNumber < page.lastPage ? pageNumber + 1 : null;

    // Positions in the A to Z list are counted from 0. Page 1 of the Z to A list holds the last PAGE_SIZE positions,
    // page 2 the PAGE_SIZE before them, and so on: this page covers startPosition up to, but not including, endPosition
    Integer endPosition = total - (pageNumber - 1) * PAGE_SIZE;
    // A page beyond the beginning of the list has nothing to show
    if (endPosition <= 0) {
      return page;
    }
    Integer startPosition = Math.max(0, endPosition - PAGE_SIZE);

    // The API pages (numbered from 1) that hold those positions
    Integer firstApiPageNumber = divide(startPosition, PAGE_SIZE, RoundingMode.FLOOR) + 1;
    Integer lastApiPageNumber = divide(endPosition - 1, PAGE_SIZE, RoundingMode.FLOOR) + 1;

    // Read those pages in order, joining their rows into one A to Z list; page 1 is already in hand
    List<BreedRow> joinedRows = new List<BreedRow>();
    for (Integer apiPage = firstApiPageNumber; apiPage <= lastApiPageNumber; apiPage++) {
      BreedPage source = apiPage == 1 ? firstApiPage : loadApiPage(apiPage);
      joinedRows.addAll(source.breeds);
    }

    // The joined list starts at the first position of the first page we read, so the wanted rows start at "offset"
    Integer offset = startPosition - (firstApiPageNumber - 1) * PAGE_SIZE;
    // Never read past the rows we really received, in case the API list changed between the calls
    Integer stop = Math.min(offset + (endPosition - startPosition), joinedRows.size());

    // Walking the wanted rows from the last to the first is what reverses them
    for (Integer i = stop - 1; i >= offset; i--) {
      page.breeds.add(joinedRows[i]);
    }
    return page;
  }

  // Divides two whole numbers and rounds the result as asked; Apex has no integer division, so Decimal does the work
  private static Integer divide(Integer dividend, Integer divisor, RoundingMode mode) {
    Decimal quotient = dividend;
    return quotient.divide(divisor, 0, mode).intValue();
  }

  // Calls the Dog API for one page and returns the raw JSON text; any failure becomes a readable error.
  // Errors are logged at ERROR level so support can see the technical cause behind the friendly message
  @SuppressWarnings('PMD.AvoidDebugStatements')
  private static String fetchPageBody(Integer pageNumber) {
    // Build the request: the Named Credential supplies the host, we add the page and the page size
    HttpRequest request = new HttpRequest();
    request.setEndpoint(ENDPOINT + '?page[number]=' + pageNumber + '&page[size]=' + PAGE_SIZE);
    request.setMethod('GET');
    request.setHeader('Accept', 'application/json');
    request.setTimeout(TIMEOUT_MS);

    // Send it; a timeout or network failure is turned into a message the user can read
    HttpResponse response;
    try {
      response = new Http().send(request);
    } catch (CalloutException error) {
      // The technical detail goes to the debug log, the user gets a short message
      System.debug(LoggingLevel.ERROR, 'Dog API callout failed: ' + error.getMessage());
      throw buildException('Could not reach the Dog API. Please try again.');
    }

    // Anything but 200 means the API did not give us a page
    if (response.getStatusCode() != 200) {
      throw buildException(
        'The Dog API answered with status ' + response.getStatusCode() + '. Please try again later.'
      );
    }
    return response.getBody();
  }

  // Fills recordId on every row whose breed already exists in the org
  private static void markExistingBreeds(BreedPage page) {
    // Collect the API ids of the breeds on this page
    Set<String> externalIds = new Set<String>();
    for (BreedRow row : page.breeds) {
      externalIds.add(row.externalId);
    }

    // One query finds which of them already exist in the org
    Map<String, Id> recordIds = findExisting(externalIds);

    // A row gets its record id when it exists, and stays empty when it does not
    for (BreedRow row : page.breeds) {
      row.recordId = recordIds.get(row.externalId);
    }
  }

  // Looks up which API ids already exist as records; returns {API id -> record id}.
  // Errors are logged at ERROR level so support can see the technical cause behind the friendly message
  @SuppressWarnings('PMD.AvoidDebugStatements')
  private static Map<String, Id> findExisting(Set<String> externalIds) {
    Map<String, Id> recordIdsByExternalId = new Map<String, Id>();

    // Nothing to look up, so there is no reason to query
    if (externalIds.isEmpty()) {
      return recordIdsByExternalId;
    }

    try {
      // One query for all the ids; USER_MODE applies the running user's object, field and sharing permissions
      for (Dog_Breed__c breed : [
        SELECT Id, External_Id__c
        FROM Dog_Breed__c
        WHERE External_Id__c IN :externalIds
        WITH USER_MODE
      ]) {
        recordIdsByExternalId.put(breed.External_Id__c, breed.Id);
      }
    } catch (QueryException error) {
      // Raised when the user may not read the object or its fields
      System.debug(LoggingLevel.ERROR, 'Dog Breed lookup failed: ' + error.getMessage());
      throw buildException('You do not have permission to read Dog Breed records.');
    }
    return recordIdsByExternalId;
  }

  // Builds the message shown for one row the database refused: the breed name followed by the reason
  private static String describeFailure(String breedName, Database.Error error) {
    // A duplicate external id means the breed already exists, which deserves a plain sentence
    String reason = error.getStatusCode() == StatusCode.DUPLICATE_VALUE
      ? 'already exists in the org'
      : error.getMessage();
    return describeFailure(breedName, reason);
  }

  // Builds the message shown for one failed row: the breed name followed by the reason
  private static String describeFailure(String breedName, String reason) {
    // A breed without a name still needs something to point at
    String label = String.isBlank(breedName) ? 'A breed without a name' : breedName;
    return label + ': ' + reason;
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

    // Without this, Apex's getMessage() returns a generic text instead of our message,
    // therefore the component cannot show the cause to the user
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
