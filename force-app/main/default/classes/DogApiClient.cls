/**
 * @description Talks to the Dog API: sends the request for one page of breeds and turns the JSON answer into rows for
 * the table. It knows nothing about sorting or about the records in the org.
 */
public with sharing class DogApiClient {
  // Named Credential alias plus the resource path; the real host and any authentication live in Setup
  private static final String ENDPOINT = 'callout:Dog_API/breeds';

  // How long to wait for the API, in milliseconds: 20 seconds (the default is 10); after that we fail with a clear
  // error
  private static final Integer TIMEOUT_MS = 20000;

  /**
   * How many breeds we ask the API for per page. The page loader needs it too, to work out which pages hold the
   * breeds of a page sorted from Z to A.
   */
  public static final Integer PAGE_SIZE = 10;

  // How many breeds we ask for per page when we read the whole list (for the search): the fewer the pages, the fewer
  // the callouts. If the API sends fewer than this per page, the loop in getAllBreeds simply needs more pages.
  private static final Integer FULL_LIST_PAGE_SIZE = 100;

  // The most callouts one search may make. Salesforce allows 100 per request; this keeps a safe distance from that
  // and stops the loop if the API ever sends a paging block that never ends.
  private static final Integer MAX_FULL_LIST_CALLOUTS = 50;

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
   * @description Reads one page of breeds from the Dog API, in the order the API sends them (A to Z by breed name).
   * Any failure becomes an error with a message the user can read: the API cannot be reached, it answers with an
   * error status, or its answer cannot be read. The technical cause is written to the debug log at ERROR level, so
   * support can see it behind the friendly message.
   * @param apiPage The API page to read, counted from 1.
   * @return The breeds of that page with the paging information of the API.
   */
  public static DogBreedController.BreedPage getPage(Integer apiPage) {
    return getPage(apiPage, PAGE_SIZE);
  }

  /**
   * @description Reads the whole list of breeds, in the order the API sends them (A to Z by breed name). The API has
   * no search, so the search reads everything and filters it here in Apex. The pages are large to keep the number of
   * callouts low, and the loop follows the "next" page the API names, so it works whatever page size the API really
   * allows. It fails with a readable message if the list would need more callouts than we allow.
   * @return Every breed the API has.
   */
  public static List<DogBreedController.BreedRow> getAllBreeds() {
    List<DogBreedController.BreedRow> allBreeds = new List<DogBreedController.BreedRow>();
    Integer pageNumber = 1;
    Integer callouts = 0;

    // The API leaves "next" out on the last page, which ends the loop
    while (pageNumber != null) {
      if (callouts == MAX_FULL_LIST_CALLOUTS) {
        throw DogBreedErrors.build(System.Label.DogBreeds_ApiListTooLong);
      }
      DogBreedController.BreedPage page = getPage(pageNumber, FULL_LIST_PAGE_SIZE);
      callouts++;
      allBreeds.addAll(page.breeds);
      pageNumber = page.nextPage;
    }
    return allBreeds;
  }

  // Reads one page of the given size; the public methods above choose the size
  @SuppressWarnings('PMD.AvoidDebugStatements')
  private static DogBreedController.BreedPage getPage(Integer apiPage, Integer pageSize) {
    // Ask the API for the page
    String body = fetchPageBody(apiPage, pageSize);

    // Convert the JSON
    try {
      return parse(body);
    } catch (JSONException error) {
      System.debug(LoggingLevel.ERROR, 'Dog API response could not be parsed: ' + error.getMessage());
      throw DogBreedErrors.build(System.Label.DogBreeds_ApiUnreadable);
    }
  }

  // Calls the Dog API for one page and returns the raw JSON text; any failure becomes a readable error.
  // Errors are logged at ERROR level so support can see the technical cause behind the friendly message
  @SuppressWarnings('PMD.AvoidDebugStatements')
  private static String fetchPageBody(Integer pageNumber, Integer pageSize) {
    // Build the request: the Named Credential supplies the host, we add the page and the page size
    HttpRequest request = new HttpRequest();
    request.setEndpoint(ENDPOINT + '?page[number]=' + pageNumber + '&page[size]=' + pageSize);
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
      throw DogBreedErrors.build(System.Label.DogBreeds_ApiUnreachable);
    }

    // Anything but 200 means the API did not give us a page
    if (response.getStatusCode() != 200) {
      // The code is passed as text, so String.format does not write it with a thousands separator
      throw DogBreedErrors.build(
        String.format(System.Label.DogBreeds_ApiStatus, new List<Object>{ String.valueOf(response.getStatusCode()) })
      );
    }
    return response.getBody();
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

  // Turns the Dog API's JSON text into the page the component displays
  @TestVisible
  private static DogBreedController.BreedPage parse(String body) {
    // One call fills the whole structure; keys we did not declare in the Api classes are skipped
    ApiResponse response = (ApiResponse) JSON.deserialize(body, ApiResponse.class);
    DogBreedController.BreedPage page = new DogBreedController.BreedPage();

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
      DogBreedController.BreedRow row = new DogBreedController.BreedRow();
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
