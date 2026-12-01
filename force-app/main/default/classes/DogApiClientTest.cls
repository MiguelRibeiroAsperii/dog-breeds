/**
 * @description Tests for DogApiClient. The private methods are tested directly through @TestVisible; the
 * callout is never real: a fake Dog API (DogApiMock) answers with saved JSON from the static resources. Nothing here
 * touches the org's data, so there is no setup method and no user to run as.
 */
@SuppressWarnings('PMD.ApexUnitTestClassShouldHaveRunAs')
@IsTest
private class DogApiClientTest {
  /**
   * @description Calls getPage and returns the error message it throws; fails the test if nothing is thrown.
   * @return The message of the exception that getPage threw
   */
  private static String errorMessageFromGetPage() {
    String message;
    try {
      DogApiClient.getPage(1);
    } catch (AuraHandledException error) {
      message = error.getMessage();
    }

    // If nothing was thrown, the message is still null and this assertion fails
    Assert.isNotNull(message, 'getPage should have thrown an exception');
    return message;
  }

  /**
   * @description Scenario: the midpoint of a range is rounded half up to the requested decimals, and an incomplete
   * range gives null. Each assertion names the case it checks.
   */
  @IsTest
  static void midpointReturnsRoundedMidpointOrNull() {
    Assert.areEqual(14, DogApiClient.midpoint(12, 15, 0), '13.5 rounds half up to a whole 14');
    Assert.areEqual(25.3, DogApiClient.midpoint(20, 30.5, 1), '25.25 rounds half up to 25.3 at one decimal');
    Assert.areEqual(12, DogApiClient.midpoint(10, 14, 0), '12 exactly, so there is nothing to round');
    Assert.isNull(DogApiClient.midpoint(null, 15, 0), 'A missing minimum means no range');
    Assert.isNull(DogApiClient.midpoint(12, null, 0), 'A missing maximum means no range');
  }

  /**
   * @description Scenario: a real breed with every field present is copied into a row, with the ranges turned into
   * midpoints. Parsing does not look at the org, so the row has no record id yet.
   */
  @IsTest
  static void parseMapsAFullBreed() {
    DogBreedTypes.BreedPage page = DogApiClient.parse(DogBreedTestSupport.fixture('DogApiFirstPage'));

    // The saved first page holds three breeds
    Assert.areEqual(3, page.breeds.size(), 'The saved first page holds three breeds');

    // The first is a real breed with every field present
    DogBreedTypes.BreedRow row = page.breeds[0];
    Assert.areEqual(DogBreedTestSupport.AFFENPINSCHER_ID, row.externalId, 'The API id becomes the external id');
    Assert.areEqual('Affenpinscher', row.name, 'The name is copied as it is');
    Assert.isTrue(row.description.startsWith('The Affenpinscher'), 'The description is copied');
    Assert.areEqual(15.0, row.averageLifespan, '(14 + 16) / 2');
    Assert.areEqual(5.0, row.maleAverageWeight, '(4 + 6) / 2');
    Assert.areEqual(5.0, row.femaleAverageWeight, '(4 + 6) / 2');
    Assert.isTrue(row.hypoallergenic, 'The API marks the Affenpinscher as hypoallergenic');
    Assert.areEqual('Germany', row.originCountry, 'The country of origin is copied');
    Assert.isNull(row.recordId, 'Matching against the org happens in getBreedPage');
  }

  /**
   * @description Scenario: ranges whose middle falls exactly on a half value are rounded up: the lifespan to a
   * whole year, the weights to one decimal.
   */
  @IsTest
  static void parseRoundsHalfValuesUp() {
    DogBreedTypes.BreedRow row = DogApiClient.parse(DogBreedTestSupport.fixture('DogApiFirstPage')).breeds[1];

    Assert.areEqual(14.0, row.averageLifespan, '(12 + 15) / 2 = 13.5 rounds half up to 14');
    Assert.areEqual(25.3, row.maleAverageWeight, '(20 + 30.5) / 2 = 25.25 rounds half up to 25.3');
    Assert.areEqual(21.5, row.femaleAverageWeight, '(18 + 25) / 2');
    Assert.isFalse(row.hypoallergenic, 'This breed is not hypoallergenic');
    Assert.areEqual('Portugal', row.originCountry, 'The country of origin is copied');
  }

  /**
   * @description Scenario: a breed for which the API sends no ranges, no origin and no hypoallergenic flag. The row
   * must still be built: missing values stay empty and the flag counts as false.
   */
  @IsTest
  static void parseKeepsMissingValuesEmpty() {
    DogBreedTypes.BreedRow row = DogApiClient.parse(DogBreedTestSupport.fixture('DogApiFirstPage')).breeds[2];

    // The name is there, everything else the API left out stays empty
    Assert.areEqual('Sample Sparse Breed', row.name, 'The name is copied even when the rest is missing');
    Assert.isNull(row.averageLifespan, 'No lifespan range means no average');
    Assert.isNull(row.maleAverageWeight, 'No male weight range means no average');
    Assert.isNull(row.femaleAverageWeight, 'No female weight range means no average');
    Assert.isNull(row.originCountry, 'No origin means no country');
    Assert.isFalse(row.hypoallergenic, 'A missing flag is saved as false');
  }

  /**
   * @description Scenario: on the first page the API sends next and last, so the paging numbers are copied as they
   * are.
   */
  @IsTest
  static void parseReadsPagingOnTheFirstPage() {
    DogBreedTypes.BreedPage page = DogApiClient.parse(DogBreedTestSupport.fixture('DogApiFirstPage'));

    Assert.areEqual(1, page.currentPage, 'The page asked for');
    Assert.areEqual(2, page.nextPage, 'The API names the next page');
    Assert.areEqual(29, page.lastPage, 'The API names the last page');
    Assert.areEqual(283, page.totalRecords, 'The total number of breeds');
  }

  /**
   * @description Scenario: on the last page the API leaves out next and last. There must be no next page, and the
   * last page is the current one.
   */
  @IsTest
  static void parseHandlesTheLastPageWithoutNextAndLast() {
    DogBreedTypes.BreedPage page = DogApiClient.parse(DogBreedTestSupport.fixture('DogApiLastPage'));

    Assert.areEqual(1, page.breeds.size(), 'The last page holds one breed');
    Assert.areEqual(29, page.currentPage, 'The page asked for');
    Assert.isNull(page.nextPage, 'There is no page after the last one');
    Assert.areEqual(29, page.lastPage, 'The API sends no "last", so it is the current page');
    Assert.areEqual(283, page.totalRecords, 'The total number of breeds');
    Assert.areEqual(11.0, page.breeds[0].averageLifespan, '(10 + 12) / 2');
  }

  /**
   * @description Scenario: the response has paging but no list of breeds. The page is empty, not null, and keeps
   * its paging numbers.
   */
  @IsTest
  static void parseHandlesAResponseWithoutData() {
    DogBreedTypes.BreedPage page = DogApiClient.parse(
      '{"meta":{"pagination":{"current":1,"next":2,"last":29,"records":283}}}'
    );

    Assert.isTrue(page.breeds.isEmpty(), 'There are no breeds, but the list exists');
    Assert.areEqual(1, page.currentPage, 'The paging numbers are still read');
    Assert.areEqual(283, page.totalRecords, 'The total is still read');
  }

  /**
   * @description Scenario: the response has breeds but no paging block, so every paging number stays empty instead
   * of failing.
   */
  @IsTest
  static void parseHandlesAResponseWithoutPaging() {
    DogBreedTypes.BreedPage page = DogApiClient.parse('{"data":[{"id":"plain-1","attributes":{"name":"Plain"}}]}');

    Assert.areEqual(1, page.breeds.size(), 'The breed is still read');
    Assert.areEqual('Plain', page.breeds[0].name, 'The name is copied');
    Assert.isNull(page.currentPage, 'Without a paging block there is no current page');
    Assert.isNull(page.nextPage, 'Without a paging block there is no next page');
    Assert.isNull(page.lastPage, 'Without a paging block there is no last page');
    Assert.isNull(page.totalRecords, 'Without a paging block there is no total');
  }

  /**
   * @description Scenario: the API answers normally (status 200), so getPage returns the parsed page.
   */
  @IsTest
  static void getPageReturnsTheParsedPage() {
    Test.setMock(
      HttpCalloutMock.class,
      new DogBreedTestSupport.DogApiMock(200, DogBreedTestSupport.fixture('DogApiFirstPage'))
    );

    DogBreedTypes.BreedPage page = DogApiClient.getPage(1);

    Assert.areEqual(3, page.breeds.size(), 'The page holds the three breeds of the answer');
    Assert.areEqual(1, page.currentPage, 'The current page comes from the answer');
    Assert.areEqual(2, page.nextPage, 'The next page comes from the answer');
  }

  /**
   * @description Scenario: asking for page 3 sends a GET to the Named Credential with page number 3 and a page size
   * of 10.
   */
  @IsTest
  static void getPageAsksForTheRequestedPage() {
    DogBreedTestSupport.DogApiMock mock = new DogBreedTestSupport.DogApiMock(
      200,
      DogBreedTestSupport.fixture('DogApiFirstPage')
    );
    Test.setMock(HttpCalloutMock.class, mock);

    DogApiClient.getPage(3);

    Assert.areEqual(
      'callout:Dog_API/breeds?page[number]=3&page[size]=10',
      mock.lastRequest.getEndpoint(),
      'Page number 3 and size 10, through the Named Credential'
    );
    Assert.areEqual('GET', mock.lastRequest.getMethod(), 'Reading a page is a GET');
  }

  /**
   * @description Scenario: the API answers with an error status (500), so the user gets a message that names the
   * status.
   */
  @IsTest
  static void getPageFailsOnAnErrorStatus() {
    Test.setMock(HttpCalloutMock.class, new DogBreedTestSupport.DogApiMock(500, '{}'));

    Assert.areEqual(
      String.format(System.Label.DogBreeds_ApiStatus, new List<Object>{ '500' }),
      errorMessageFromGetPage(),
      'The message names the status'
    );
  }

  /**
   * @description Scenario: the API answers 200 but the body is not valid JSON, so the user gets a readable message
   * instead of a crash.
   */
  @IsTest
  static void getPageFailsOnUnreadableJson() {
    Test.setMock(HttpCalloutMock.class, new DogBreedTestSupport.DogApiMock(200, 'this is not json'));

    Assert.areEqual(
      System.Label.DogBreeds_ApiUnreadable,
      errorMessageFromGetPage(),
      'Unreadable JSON gives a readable message'
    );
  }

  /**
   * @description Scenario: the API cannot be reached at all (timeout or network failure), so the user gets a short
   * message.
   */
  @IsTest
  static void getPageFailsWhenTheApiIsUnreachable() {
    Test.setMock(HttpCalloutMock.class, new DogBreedTestSupport.DogApiMock(0, null).unreachable());

    Assert.areEqual(
      System.Label.DogBreeds_ApiUnreachable,
      errorMessageFromGetPage(),
      'A network failure gives a readable message'
    );
  }

  /**
   * @description Scenario: reading the whole list asks for pages of 100 and follows the "next" page of the API. With
   * 250 breeds that is three callouts, and the breeds come back in the order of the API.
   */
  @IsTest
  static void getAllBreedsFollowsTheNextPage() {
    DogBreedTestSupport.PagedDogApiMock mock = new DogBreedTestSupport.PagedDogApiMock(250);
    Test.setMock(HttpCalloutMock.class, mock);

    List<DogBreedTypes.BreedRow> breeds = DogApiClient.getAllBreeds();

    Assert.areEqual(250, breeds.size(), 'Every breed of every page is returned');
    Assert.areEqual('Breed 001', breeds[0].name, 'The first breed comes first');
    Assert.areEqual('Breed 250', breeds[249].name, 'The last breed comes last');
    Assert.areEqual(new List<Integer>{ 1, 2, 3 }, mock.requestedPages, 'Three pages, one after the other');
    Assert.areEqual(new List<Integer>{ 100, 100, 100 }, mock.requestedSizes, 'Every page asks for 100 breeds');
  }

  /**
   * @description Scenario: an API that always names a next page would loop for ever, so the search stops with a
   * readable message once it reaches the limit of callouts.
   */
  @IsTest
  static void getAllBreedsStopsWhenThePagingNeverEnds() {
    Test.setMock(
      HttpCalloutMock.class,
      new DogBreedTestSupport.DogApiMock(200, '{"data":[],"meta":{"pagination":{"current":1,"next":1,"last":2}}}')
    );
    String message;

    try {
      DogApiClient.getAllBreeds();
    } catch (AuraHandledException error) {
      message = error.getMessage();
    }

    Assert.areEqual(
      System.Label.DogBreeds_ApiListTooLong,
      message,
      'The loop stops at the limit with a readable message'
    );
  }

  /**
   * @description Scenario: the time budget of the full-list read is used up, so the loop stops with a readable message
   * before it starts a callout that could run past the platform limit.
   */
  @IsTest
  static void getAllBreedsStopsWhenTheTimeBudgetIsUsedUp() {
    DogBreedTestSupport.PagedDogApiMock mock = new DogBreedTestSupport.PagedDogApiMock(250);
    Test.setMock(HttpCalloutMock.class, mock);
    DogApiClient.fullListTimeBudgetMs = 0;
    String message;

    try {
      DogApiClient.getAllBreeds();
    } catch (AuraHandledException error) {
      message = error.getMessage();
    }

    Assert.areEqual(System.Label.DogBreeds_ApiTooSlow, message, 'Running out of time gives a readable message');
    Assert.isTrue(mock.requestedPages.isEmpty(), 'No callout is started without time left for it');
  }

  /**
   * @description Scenario: a failure of the API while the whole list is read reaches the user as the usual readable
   * message.
   */
  @IsTest
  static void getAllBreedsFailsWhenTheApiFails() {
    Test.setMock(HttpCalloutMock.class, new DogBreedTestSupport.DogApiMock(500, '{}'));
    String message;

    try {
      DogApiClient.getAllBreeds();
    } catch (AuraHandledException error) {
      message = error.getMessage();
    }

    Assert.areEqual(
      String.format(System.Label.DogBreeds_ApiStatus, new List<Object>{ '500' }),
      message,
      'The status of the failed page reaches the user'
    );
  }
}
