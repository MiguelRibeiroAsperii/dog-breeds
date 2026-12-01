/**
 * @description Calls the Dog API and turns its JSON into table rows. It knows nothing about sorting or records.
 */
public with sharing class DogApiClient {
  // The host and any authentication live in the Named Credential, not in the code
  private static final String ENDPOINT = 'callout:Dog_API/breeds';

  // 20 seconds instead of the default 10: the API can be slow
  private static final Integer TIMEOUT_MS = 20000;

  /**
   * Breeds per page. The page loader uses it to find which API pages hold a page sorted from Z to A.
   */
  public static final Integer PAGE_SIZE = 10;

  // Large pages when the search reads the whole list: fewer callouts
  private static final Integer FULL_LIST_PAGE_SIZE = 100;

  // Well below the platform limit of 100 callouts; also stops an API whose "next" page never ends
  private static final Integer MAX_FULL_LIST_CALLOUTS = 50;

  // A call needs at least this long to be worth starting
  private static final Integer MIN_CALLOUT_TIMEOUT_MS = 1000;

  // Salesforce allows 120 seconds of callout time per request. The full-list loop keeps within this budget and stops
  // with a readable message, instead of letting a slow API reach the platform limit. Tests can lower it.
  @TestVisible
  private static Integer fullListTimeBudgetMs = 100000;

  // The JSON the API sends, filled in one JSON.deserialize call. Keys that are not declared here are ignored.
  private class ApiResponse {
    public List<ApiBreed> data;
    public ApiMeta meta;
  }

  private class ApiBreed {
    public String id;
    public ApiAttributes attributes;
  }

  // male_weight and female_weight break the camelCase rule because they must match the JSON keys
  @SuppressWarnings('PMD.FieldNamingConventions')
  private class ApiAttributes {
    public String name;
    public String description;
    public ApiRange life;
    public ApiRange male_weight;
    public ApiRange female_weight;
    public Boolean hypoallergenic;
    public ApiOrigin origin;
  }

  private class ApiRange {
    public Decimal min;
    public Decimal max;
  }

  private class ApiOrigin {
    public String country;
  }

  private class ApiMeta {
    public ApiPagination pagination;
  }

  // next and last are missing on the last page
  private class ApiPagination {
    public Integer current;
    public Integer next;
    public Integer last;
    public Integer records;
  }

  /**
   * @description Reads one page of breeds, in the API's own order (A to Z). Any failure becomes a readable error; the
   * technical cause goes to the debug log.
   * @param apiPage The API page to read, counted from 1.
   * @return The breeds of that page with the API's paging information.
   */
  public static DogBreedTypes.BreedPage getPage(Integer apiPage) {
    return getPage(apiPage, PAGE_SIZE, TIMEOUT_MS);
  }

  /**
   * @description Reads the whole list, for the search of all breeds (the API cannot search). It follows the "next"
   * page the API names, so it works whatever page size the API really allows, and stops with a readable message if it
   * needs too many callouts or too much time.
   * @return Every breed the API has.
   */
  public static List<DogBreedTypes.BreedRow> getAllBreeds() {
    List<DogBreedTypes.BreedRow> allBreeds = new List<DogBreedTypes.BreedRow>();
    Integer pageNumber = 1;
    Integer callouts = 0;
    Long startedAt = System.currentTimeMillis();

    // The API leaves "next" out on the last page, which ends the loop
    while (pageNumber != null) {
      if (callouts == MAX_FULL_LIST_CALLOUTS) {
        throw DogBreedErrors.build(System.Label.DogBreeds_ApiListTooLong);
      }
      // Each call may wait only for the time the budget has left
      Integer timeLeft = fullListTimeBudgetMs - (System.currentTimeMillis() - startedAt).intValue();
      if (timeLeft < MIN_CALLOUT_TIMEOUT_MS) {
        throw DogBreedErrors.build(System.Label.DogBreeds_ApiTooSlow);
      }
      DogBreedTypes.BreedPage page = getPage(pageNumber, FULL_LIST_PAGE_SIZE, Math.min(TIMEOUT_MS, timeLeft));
      callouts++;
      allBreeds.addAll(page.breeds);
      pageNumber = page.nextPage;
    }
    return allBreeds;
  }

  @SuppressWarnings('PMD.AvoidDebugStatements')
  private static DogBreedTypes.BreedPage getPage(Integer apiPage, Integer pageSize, Integer timeoutMs) {
    String body = fetchPageBody(apiPage, pageSize, timeoutMs);
    try {
      return parse(body);
    } catch (JSONException error) {
      System.debug(LoggingLevel.ERROR, 'Dog API response could not be parsed: ' + error.getMessage());
      throw DogBreedErrors.build(System.Label.DogBreeds_ApiUnreadable);
    }
  }

  // The technical cause of a failure goes to the debug log; the user gets a short, readable message
  @SuppressWarnings('PMD.AvoidDebugStatements')
  private static String fetchPageBody(Integer pageNumber, Integer pageSize, Integer timeoutMs) {
    HttpRequest request = new HttpRequest();
    request.setEndpoint(ENDPOINT + '?page[number]=' + pageNumber + '&page[size]=' + pageSize);
    request.setMethod('GET');
    request.setHeader('Accept', 'application/json');
    request.setTimeout(timeoutMs);

    HttpResponse response;
    try {
      response = new Http().send(request);
    } catch (CalloutException error) {
      System.debug(LoggingLevel.ERROR, 'Dog API callout failed: ' + error.getMessage());
      throw DogBreedErrors.build(System.Label.DogBreeds_ApiUnreachable);
    }

    if (response.getStatusCode() != 200) {
      // The code is passed as text, so String.format does not add a thousands separator
      throw DogBreedErrors.build(
        String.format(System.Label.DogBreeds_ApiStatus, new List<Object>{ String.valueOf(response.getStatusCode()) })
      );
    }
    return response.getBody();
  }

  // The midpoint rounded half up, or null when one end of the range is missing
  @TestVisible
  private static Decimal midpoint(Decimal low, Decimal high, Integer decimalDigits) {
    if (low == null || high == null) {
      return null;
    }
    return ((low + high) / 2).setScale(decimalDigits, RoundingMode.HALF_UP);
  }

  @TestVisible
  private static DogBreedTypes.BreedPage parse(String body) {
    ApiResponse response = (ApiResponse) JSON.deserialize(body, ApiResponse.class);
    DogBreedTypes.BreedPage page = new DogBreedTypes.BreedPage();

    ApiPagination paging = response.meta?.pagination;
    if (paging != null) {
      page.currentPage = paging.current;
      page.nextPage = paging.next;
      // The API leaves "last" out on the last page, so the current page is the last one
      page.lastPage = paging.last ?? paging.current;
      page.totalRecords = paging.records;
    }

    if (response.data == null) {
      return page;
    }

    for (ApiBreed item : response.data) {
      ApiAttributes attributes = item.attributes;
      DogBreedTypes.BreedRow row = new DogBreedTypes.BreedRow();
      row.externalId = item.id;
      // "?." gives null instead of failing when a part of the breed is missing
      row.name = attributes?.name;
      row.description = attributes?.description;
      // Lifespan in whole years, weights with one decimal
      row.averageLifespan = midpoint(attributes?.life?.min, attributes?.life?.max, 0);
      row.maleAverageWeight = midpoint(attributes?.male_weight?.min, attributes?.male_weight?.max, 1);
      row.femaleAverageWeight = midpoint(attributes?.female_weight?.min, attributes?.female_weight?.max, 1);
      // A checkbox cannot be empty, so a missing value counts as false
      row.hypoallergenic = attributes?.hypoallergenic == true;
      row.originCountry = attributes?.origin?.country;
      page.breeds.add(row);
    }
    return page;
  }
}
