/**
 * @description Tests for DogBreedController. The private methods are tested directly through @TestVisible; the
 * callout is never real: a fake Dog API (DogApiMock) answers with saved JSON from the static resources. Pure
 * parsing tests have no user to run as; the tests that touch data use System.runAs.
 */
@SuppressWarnings('PMD.ApexUnitTestClassShouldHaveRunAs')
@IsTest
private class DogBreedControllerTest {
  // The API id of the Affenpinscher, the real breed in the saved first page
  private static final String AFFENPINSCHER_ID = '036feed0-da8a-42c9-ab9a-57449b530b13';

  /**
   * @description One row of the midpoint test table: the inputs and the expected result
   */
  private class MidpointCase {
    public Decimal low;
    public Decimal high;
    public Integer decimalDigits;
    public Decimal expected;

    /**
     * @description Constructor to create a case with the given inputs and expected result
     * @param low The lower bound of the range, or null if missing
     * @param high The upper bound of the range, or null if missing
     * @param decimalDigits The number of decimal digits to round to
     * @param expected The expected result of midpoint(low, high, decimalDigits), or null if the range is incomplete
     */
    public MidpointCase(Decimal low, Decimal high, Integer decimalDigits, Decimal expected) {
      this.low = low;
      this.high = high;
      this.decimalDigits = decimalDigits;
      this.expected = expected;
    }
  }

  /**
   * @description A fake Dog API for tests: answers with the given status and body, or fails like a network error
   */
  private class DogApiMock implements HttpCalloutMock {
    private Integer status;
    private String body;
    private Boolean failsLikeANetworkError = false;
    // The request the code sent, kept so tests can check it
    public HttpRequest lastRequest;

    /**
     * @description Constructor: the status and body are what the API would have sent
     * @param status The HTTP status code the fake API answers with
     * @param body The response body the fake API sends
     */
    public DogApiMock(Integer status, String body) {
      this.status = status;
      this.body = body;
    }

    /**
     * @description A mock whose callout throws, as when the API cannot be reached
     * @return This mock, now set to fail like a network error
     */
    public DogApiMock unreachable() {
      this.failsLikeANetworkError = true;
      return this;
    }

    /**
     * @description The callout mock interface: returns the response or throws, and keeps the request for later
     * inspection
     * @param request The request the code under test sent
     * @return The fake response, or an exception when the mock is set to fail
     */
    public HttpResponse respond(HttpRequest request) {
      lastRequest = request;
      if (failsLikeANetworkError) {
        throw new CalloutException('Read timed out');
      }
      HttpResponse response = new HttpResponse();
      response.setStatusCode(status);
      response.setHeader('Content-Type', 'application/json');
      response.setBody(body);
      return response;
    }
  }

  /**
   * @description A fake Dog API that serves a generated list of breeds page by page, like the real API: breed number
   * n is called "Breed 0nn" and has the id "id-n", so the list is already in A to Z order. It remembers which pages
   * were asked for, so tests can check how many callouts a page costs.
   */
  private class PagedDogApiMock implements HttpCalloutMock {
    private Integer total;
    // The API page numbers that were asked for, in the order of the requests
    public List<Integer> requestedPages = new List<Integer>();

    /**
     * @description Constructor: the number of breeds the fake API has in total
     * @param total How many breeds the fake list holds
     */
    public PagedDogApiMock(Integer total) {
      this.total = total;
    }

    /**
     * @description The callout mock interface: builds the page that was asked for, with its paging block
     * @param request The request the code under test sent
     * @return The fake response holding the requested page
     */
    public HttpResponse respond(HttpRequest request) {
      // The page number sits between "page[number]=" and the next "&" of the endpoint
      Integer page = Integer.valueOf(request.getEndpoint().substringBetween('page[number]=', '&'));
      requestedPages.add(page);

      // Ten breeds per page, as the code asks for; the last page may hold fewer
      List<Object> items = new List<Object>();
      for (Integer position = (page - 1) * 10 + 1; position <= Math.min(page * 10, total); position++) {
        items.add(
          new Map<String, Object>{
            'id' => 'id-' + position,
            'attributes' => new Map<String, Object>{ 'name' => 'Breed ' + String.valueOf(position).leftPad(3, '0') }
          }
        );
      }

      // Like the real API, "next" and "last" are left out on the last page
      Integer lastPage = Math.ceil(total / 10.0).intValue();
      Map<String, Object> pagination = new Map<String, Object>{ 'current' => page, 'records' => total };
      if (page < lastPage) {
        pagination.put('next', page + 1);
        pagination.put('last', lastPage);
      }

      HttpResponse response = new HttpResponse();
      response.setStatusCode(200);
      response.setHeader('Content-Type', 'application/json');
      response.setBody(
        JSON.serialize(
          new Map<String, Object>{ 'data' => items, 'meta' => new Map<String, Object>{ 'pagination' => pagination } }
        )
      );
      return response;
    }
  }

  /**
   * @description Runs once before the tests. It creates the user who has the Dog Breed permission set and one
   * existing breed, so tests that read the database or call getBreedPage do not depend on who runs them. Salesforce
   * still counts this data as uncommitted work, so tests that call out wrap the call in startTest and stopTest.
   */
  @TestSetup
  static void createTestData() {
    User manager = createUser(true);

    // Users and Dog Breed records cannot be created in the same context, so the breed is created as the manager
    System.runAs(manager) {
      insert new Dog_Breed__c(Name = 'Affenpinscher', External_Id__c = AFFENPINSCHER_ID);
    }
  }

  /**
   * @description Creates a standard user for runAs tests, with or without the Dog Breed permission set
   * @param withPermissionSet true to assign the Dog Breed Manager permission set to the new user
   * @return The inserted user
   */
  private static User createUser(Boolean withPermissionSet) {
    Profile standardProfile = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1];
    String unique = String.valueOf(DateTime.now().getTime());
    User testUser = new User(
      Alias = withPermissionSet ? 'dogmgr' : 'dogout',
      Email = 'dogbreed.' + unique + '@example.com',
      EmailEncodingKey = 'UTF-8',
      LastName = withPermissionSet ? 'Manager' : 'Outsider',
      LanguageLocaleKey = 'en_US',
      LocaleSidKey = 'en_US',
      ProfileId = standardProfile.Id,
      TimeZoneSidKey = 'Europe/Lisbon',
      Username = 'dogbreed.' + unique + '@example.com'
    );
    insert testUser;

    // The permission set is what lets this user read and write Dog Breed records
    if (withPermissionSet) {
      PermissionSet manager = [SELECT Id FROM PermissionSet WHERE Name = 'Dog_Breed_Manager' LIMIT 1];
      insert new PermissionSetAssignment(AssigneeId = testUser.Id, PermissionSetId = manager.Id);
    }
    return testUser;
  }

  /**
   * @description Creates a user who may read Dog Breed records but not create, edit or delete them. The permission
   * set is built inside the test, so no extra metadata is needed.
   * @return The inserted user
   */
  private static User createReadOnlyUser() {
    User viewer = createUser(false);
    PermissionSet readOnly = new PermissionSet(Name = 'Dog_Breed_Read_Only_Test', Label = 'Dog Breed read only test');
    insert readOnly;
    insert new ObjectPermissions(ParentId = readOnly.Id, SobjectType = 'Dog_Breed__c', PermissionsRead = true);
    insert new PermissionSetAssignment(AssigneeId = viewer.Id, PermissionSetId = readOnly.Id);
    return viewer;
  }

  /**
   * @description The user created in the setup method; tests run as this user to behave like a person with the
   * permission set
   * @return The user with the Dog Breed Manager permission set
   */
  private static User manager() {
    return [SELECT Id FROM User WHERE Alias = 'dogmgr' AND Username LIKE 'dogbreed.%' LIMIT 1];
  }

  /**
   * @description Reads a saved Dog API response from the static resources
   * @param resourceName The name of the static resource that holds the saved API response
   * @return The text of the saved response
   */
  private static String fixture(String resourceName) {
    return [SELECT Body FROM StaticResource WHERE Name = :resourceName LIMIT 1].Body.toString();
  }

  /**
   * @description Calls getBreedPage and returns the error message it throws; fails the test if nothing is thrown.
   * The callout runs inside startTest and stopTest because the setup method's data would otherwise block it.
   * @param descending true to ask for the list from Z to A, false for A to Z
   * @return The message of the exception that getBreedPage threw
   */
  private static String errorMessageFromGetBreedPage(Boolean descending) {
    String message;
    Test.startTest();
    try {
      DogBreedController.getBreedPage(1, descending);
    } catch (AuraHandledException error) {
      message = error.getMessage();
    }
    Test.stopTest();

    // If nothing was thrown, the message is still null and this assertion fails
    Assert.isNotNull(message, 'getBreedPage should have thrown an exception');
    return message;
  }

  /**
   * @description Scenario: the midpoint of a range is rounded half up to the requested decimals, and an incomplete
   * range gives null. Every case calls midpoint and compares the result; the message names the case that fails.
   */
  @IsTest
  static void midpointReturnsRoundedMidpointOrNull() {
    List<MidpointCase> cases = new List<MidpointCase>{
      // 13.5 rounds half up to a whole 14
      new MidpointCase(12, 15, 0, 14),
      // 25.25 rounds half up to 25.3 at one decimal
      new MidpointCase(20, 30.5, 1, 25.3),
      // 12 exactly, so nothing to round
      new MidpointCase(10, 14, 0, 12),
      // A missing minimum means no range
      new MidpointCase(null, 15, 0, null),
      // A missing maximum means no range
      new MidpointCase(12, null, 0, null)
    };

    // Run each case and assert the result is as expected
    for (MidpointCase testCase : cases) {
      Decimal actual = DogBreedController.midpoint(testCase.low, testCase.high, testCase.decimalDigits);
      Assert.areEqual(
        testCase.expected,
        actual,
        'midpoint(' + testCase.low + ', ' + testCase.high + ', ' + testCase.decimalDigits + ')'
      );
    }
  }

  /**
   * @description Scenario: an exception built with a message reports that same message, so the component can show
   * the cause to the user instead of a generic text.
   */
  @IsTest
  static void buildExceptionKeepsItsMessage() {
    AuraHandledException error = DogBreedController.buildException('Could not reach the Dog API');

    Assert.areEqual('Could not reach the Dog API', error.getMessage());
  }

  /**
   * @description Scenario: a real breed with every field present is copied into a row, with the ranges turned into
   * midpoints. Parsing does not look at the org, so the row has no record id yet.
   */
  @IsTest
  static void parseMapsAFullBreed() {
    DogBreedController.BreedPage page = DogBreedController.parse(fixture('DogApiFirstPage'));

    // The saved first page holds three breeds
    Assert.areEqual(3, page.breeds.size());

    // The first is a real breed with every field present
    DogBreedController.BreedRow row = page.breeds[0];
    Assert.areEqual(AFFENPINSCHER_ID, row.externalId);
    Assert.areEqual('Affenpinscher', row.name);
    Assert.isTrue(row.description.startsWith('The Affenpinscher'), 'The description is copied');
    Assert.areEqual(15.0, row.averageLifespan, '(14 + 16) / 2');
    Assert.areEqual(5.0, row.maleAverageWeight, '(4 + 6) / 2');
    Assert.areEqual(5.0, row.femaleAverageWeight, '(4 + 6) / 2');
    Assert.isTrue(row.hypoallergenic);
    Assert.areEqual('Germany', row.originCountry);
    Assert.isNull(row.recordId, 'Matching against the org happens in getBreedPage');
  }

  /**
   * @description Scenario: ranges whose middle falls exactly on a half value are rounded up: the lifespan to a
   * whole year, the weights to one decimal.
   */
  @IsTest
  static void parseRoundsHalfValuesUp() {
    DogBreedController.BreedRow row = DogBreedController.parse(fixture('DogApiFirstPage')).breeds[1];

    Assert.areEqual(14.0, row.averageLifespan, '(12 + 15) / 2 = 13.5 rounds half up to 14');
    Assert.areEqual(25.3, row.maleAverageWeight, '(20 + 30.5) / 2 = 25.25 rounds half up to 25.3');
    Assert.areEqual(21.5, row.femaleAverageWeight, '(18 + 25) / 2');
    Assert.isFalse(row.hypoallergenic);
    Assert.areEqual('Portugal', row.originCountry);
  }

  /**
   * @description Scenario: a breed for which the API sends no ranges, no origin and no hypoallergenic flag. The row
   * must still be built: missing values stay empty and the flag counts as false.
   */
  @IsTest
  static void parseKeepsMissingValuesEmpty() {
    DogBreedController.BreedRow row = DogBreedController.parse(fixture('DogApiFirstPage')).breeds[2];

    // The name is there, everything else the API left out stays empty
    Assert.areEqual('Sample Sparse Breed', row.name);
    Assert.isNull(row.averageLifespan);
    Assert.isNull(row.maleAverageWeight);
    Assert.isNull(row.femaleAverageWeight);
    Assert.isNull(row.originCountry);
    Assert.isFalse(row.hypoallergenic, 'A missing flag is saved as false');
  }

  /**
   * @description Scenario: on the first page the API sends next and last, so the paging numbers are copied as they
   * are.
   */
  @IsTest
  static void parseReadsPagingOnTheFirstPage() {
    DogBreedController.BreedPage page = DogBreedController.parse(fixture('DogApiFirstPage'));

    Assert.areEqual(1, page.currentPage);
    Assert.areEqual(2, page.nextPage);
    Assert.areEqual(29, page.lastPage);
    Assert.areEqual(283, page.totalRecords);
  }

  /**
   * @description Scenario: on the last page the API leaves out next and last. There must be no next page, and the
   * last page is the current one.
   */
  @IsTest
  static void parseHandlesTheLastPageWithoutNextAndLast() {
    DogBreedController.BreedPage page = DogBreedController.parse(fixture('DogApiLastPage'));

    Assert.areEqual(1, page.breeds.size());
    Assert.areEqual(29, page.currentPage);
    Assert.isNull(page.nextPage, 'There is no page after the last one');
    Assert.areEqual(29, page.lastPage, 'The API sends no "last", so it is the current page');
    Assert.areEqual(283, page.totalRecords);
    Assert.areEqual(11.0, page.breeds[0].averageLifespan, '(10 + 12) / 2');
  }

  /**
   * @description Scenario: the response has paging but no list of breeds. The page is empty, not null, and keeps
   * its paging numbers.
   */
  @IsTest
  static void parseHandlesAResponseWithoutData() {
    DogBreedController.BreedPage page = DogBreedController.parse(
      '{"meta":{"pagination":{"current":1,"next":2,"last":29,"records":283}}}'
    );

    Assert.isTrue(page.breeds.isEmpty(), 'There are no breeds, but the list exists');
    Assert.areEqual(1, page.currentPage);
    Assert.areEqual(283, page.totalRecords);
  }

  /**
   * @description Scenario: the response has breeds but no paging block, so every paging number stays empty instead
   * of failing.
   */
  @IsTest
  static void parseHandlesAResponseWithoutPaging() {
    DogBreedController.BreedPage page = DogBreedController.parse(
      '{"data":[{"id":"plain-1","attributes":{"name":"Plain"}}]}'
    );

    Assert.areEqual(1, page.breeds.size());
    Assert.areEqual('Plain', page.breeds[0].name);
    Assert.isNull(page.currentPage);
    Assert.isNull(page.nextPage);
    Assert.isNull(page.lastPage);
    Assert.isNull(page.totalRecords);
  }

  /**
   * @description Scenario: the API answers normally (status 200), so getBreedPage returns the parsed page.
   */
  @IsTest
  static void getBreedPageReturnsTheParsedPage() {
    Test.setMock(HttpCalloutMock.class, new DogApiMock(200, fixture('DogApiFirstPage')));

    System.runAs(manager()) {
      // The callout runs inside startTest and stopTest so the setup data does not block it
      Test.startTest();
      DogBreedController.BreedPage page = DogBreedController.getBreedPage(1, false);
      Test.stopTest();

      Assert.areEqual(3, page.breeds.size());
      Assert.areEqual(1, page.currentPage);
      Assert.areEqual(2, page.nextPage);
    }
  }

  /**
   * @description Scenario: asking for page 3 sends a GET to the Named Credential with page number 3 and a page size
   * of 10.
   */
  @IsTest
  static void getBreedPageAsksForTheRequestedPage() {
    DogApiMock mock = new DogApiMock(200, fixture('DogApiFirstPage'));
    Test.setMock(HttpCalloutMock.class, mock);

    System.runAs(manager()) {
      Test.startTest();
      DogBreedController.getBreedPage(3, false);
      Test.stopTest();

      Assert.areEqual('callout:Dog_API/breeds?page[number]=3&page[size]=10', mock.lastRequest.getEndpoint());
      Assert.areEqual('GET', mock.lastRequest.getMethod());
    }
  }

  /**
   * @description Scenario: a page number that is missing, zero or negative is not valid, so page 1 is requested
   * instead.
   */
  @IsTest
  static void getBreedPageFallsBackToPageOneForBadInput() {
    DogApiMock mock = new DogApiMock(200, fixture('DogApiFirstPage'));
    Test.setMock(HttpCalloutMock.class, mock);

    System.runAs(manager()) {
      Test.startTest();
      // Missing, zero and negative page numbers all ask for page 1
      for (Integer badInput : new List<Integer>{ null, 0, -5 }) {
        DogBreedController.getBreedPage(badInput, false);
        Assert.areEqual(
          'callout:Dog_API/breeds?page[number]=1&page[size]=10',
          mock.lastRequest.getEndpoint(),
          'Input ' + badInput + ' should ask for page 1'
        );
      }
      Test.stopTest();
    }
  }

  /**
   * @description Scenario: one breed of the page (the Affenpinscher, created in the setup method) already exists in
   * the org. Its row carries the record id; the breeds that do not exist have none.
   */
  @IsTest
  static void getBreedPageMarksBreedsThatAlreadyExist() {
    Test.setMock(HttpCalloutMock.class, new DogApiMock(200, fixture('DogApiFirstPage')));
    Dog_Breed__c existing = [SELECT Id FROM Dog_Breed__c WHERE External_Id__c = :AFFENPINSCHER_ID LIMIT 1];

    System.runAs(manager()) {
      Test.startTest();
      DogBreedController.BreedPage page = DogBreedController.getBreedPage(1, false);
      Test.stopTest();

      Assert.areEqual(existing.Id, page.breeds[0].recordId, 'An existing breed carries its record id');
      Assert.isNull(page.breeds[1].recordId, 'A breed that is not in the org has no record id');
      Assert.isNull(page.breeds[2].recordId, 'A breed that is not in the org has no record id');
    }
  }

  /**
   * @description Scenario: the list read from Z to A starts with the end of the A to Z list, reversed. With 25 breeds,
   * page 1 holds breeds 25 down to 16. They sit on API pages 2 and 3, so three callouts are made: page 1 to learn the
   * total, then pages 2 and 3.
   */
  @IsTest
  static void getBreedPageDescendingStartsFromTheEndOfTheList() {
    PagedDogApiMock mock = new PagedDogApiMock(25);
    Test.setMock(HttpCalloutMock.class, mock);

    System.runAs(manager()) {
      Test.startTest();
      DogBreedController.BreedPage page = DogBreedController.getBreedPage(1, true);
      Test.stopTest();

      Assert.areEqual(10, page.breeds.size());
      Assert.areEqual('Breed 025', page.breeds[0].name);
      Assert.areEqual('Breed 016', page.breeds[9].name);
      Assert.areEqual(1, page.currentPage);
      Assert.areEqual(2, page.nextPage);
      Assert.areEqual(3, page.lastPage);
      Assert.areEqual(25, page.totalRecords);
      Assert.areEqual(new List<Integer>{ 1, 2, 3 }, mock.requestedPages);
    }
  }

  /**
   * @description Scenario: a page in the middle of the Z to A list. Page 2 of 25 breeds holds breeds 15 down to 6,
   * which sit on API pages 1 and 2, and page 1 is reused, so only two callouts are made.
   */
  @IsTest
  static void getBreedPageDescendingBuildsAPageInTheMiddle() {
    PagedDogApiMock mock = new PagedDogApiMock(25);
    Test.setMock(HttpCalloutMock.class, mock);

    System.runAs(manager()) {
      Test.startTest();
      DogBreedController.BreedPage page = DogBreedController.getBreedPage(2, true);
      Test.stopTest();

      Assert.areEqual(10, page.breeds.size());
      Assert.areEqual('Breed 015', page.breeds[0].name);
      Assert.areEqual('Breed 006', page.breeds[9].name);
      Assert.areEqual(3, page.nextPage);
      Assert.areEqual(new List<Integer>{ 1, 2 }, mock.requestedPages);
    }
  }

  /**
   * @description Scenario: the last page of the Z to A list holds the first breeds of the A to Z list, reversed, and
   * is shorter than the others. Page 3 of 25 breeds holds breeds 5 down to 1, all on API page 1, so one callout is
   * enough and there is no next page.
   */
  @IsTest
  static void getBreedPageDescendingEndsWithTheStartOfTheList() {
    PagedDogApiMock mock = new PagedDogApiMock(25);
    Test.setMock(HttpCalloutMock.class, mock);

    System.runAs(manager()) {
      Test.startTest();
      DogBreedController.BreedPage page = DogBreedController.getBreedPage(3, true);
      Test.stopTest();

      Assert.areEqual(5, page.breeds.size());
      Assert.areEqual('Breed 005', page.breeds[0].name);
      Assert.areEqual('Breed 001', page.breeds[4].name);
      Assert.isNull(page.nextPage, 'The last page has no next page');
      Assert.areEqual(new List<Integer>{ 1 }, mock.requestedPages);
    }
  }

  /**
   * @description Scenario: the number of breeds fills whole pages (20 breeds, 10 per page). Page 1 of the Z to A list
   * holds breeds 20 down to 11, which are exactly API page 2, so no breed is lost or repeated at the boundary.
   */
  @IsTest
  static void getBreedPageDescendingHandlesAListThatFillsWholePages() {
    PagedDogApiMock mock = new PagedDogApiMock(20);
    Test.setMock(HttpCalloutMock.class, mock);

    System.runAs(manager()) {
      Test.startTest();
      DogBreedController.BreedPage page = DogBreedController.getBreedPage(1, true);
      Test.stopTest();

      Assert.areEqual(10, page.breeds.size());
      Assert.areEqual('Breed 020', page.breeds[0].name);
      Assert.areEqual('Breed 011', page.breeds[9].name);
      Assert.areEqual(2, page.lastPage);
      Assert.areEqual(new List<Integer>{ 1, 2 }, mock.requestedPages);
    }
  }

  /**
   * @description Scenario: a page past the end of the Z to A list is empty and costs no extra callout; it still
   * reports how many pages there are.
   */
  @IsTest
  static void getBreedPageDescendingBeyondTheEndIsEmpty() {
    PagedDogApiMock mock = new PagedDogApiMock(25);
    Test.setMock(HttpCalloutMock.class, mock);

    System.runAs(manager()) {
      Test.startTest();
      DogBreedController.BreedPage page = DogBreedController.getBreedPage(4, true);
      Test.stopTest();

      Assert.isTrue(page.breeds.isEmpty(), 'There is nothing beyond the last page');
      Assert.areEqual(3, page.lastPage);
      Assert.isNull(page.nextPage);
      Assert.areEqual(new List<Integer>{ 1 }, mock.requestedPages);
    }
  }

  /**
   * @description Scenario: the rows of a Z to A page get their record id like the rows of any other page. Breed 25
   * exists in the org, so the first row of page 1 carries its record id and the next row has none.
   */
  @IsTest
  static void getBreedPageDescendingMarksBreedsThatAlreadyExist() {
    Test.setMock(HttpCalloutMock.class, new PagedDogApiMock(25));

    System.runAs(manager()) {
      Dog_Breed__c existing = new Dog_Breed__c(Name = 'Breed 025', External_Id__c = 'id-25');
      insert existing;

      Test.startTest();
      DogBreedController.BreedPage page = DogBreedController.getBreedPage(1, true);
      Test.stopTest();

      Assert.areEqual(existing.Id, page.breeds[0].recordId, 'An existing breed carries its record id');
      Assert.isNull(page.breeds[1].recordId, 'A breed that is not in the org has no record id');
    }
  }

  /**
   * @description Scenario: the API gives no paging block, so the total is unknown and the list cannot be cut from the
   * end. The user gets a readable message instead of a wrong page.
   */
  @IsTest
  static void getBreedPageDescendingFailsWhenTheTotalIsUnknown() {
    Test.setMock(HttpCalloutMock.class, new DogApiMock(200, '{"data":[]}'));

    Assert.areEqual(
      'The Dog API did not say how many breeds it has, so the list cannot be sorted Z to A.',
      errorMessageFromGetBreedPage(true)
    );
  }

  /**
   * @description Scenario: a missing direction counts as A to Z, which is the order of the API, so page 2 is simply
   * API page 2 and one callout is made. An explicit false behaves the same way.
   */
  @IsTest
  static void getBreedPageWithoutADirectionIsAscending() {
    System.runAs(manager()) {
      Test.startTest();
      // Missing and false both mean A to Z
      for (Boolean direction : new List<Boolean>{ null, false }) {
        PagedDogApiMock mock = new PagedDogApiMock(25);
        Test.setMock(HttpCalloutMock.class, mock);

        DogBreedController.BreedPage page = DogBreedController.getBreedPage(2, direction);

        Assert.areEqual('Breed 011', page.breeds[0].name, 'Direction ' + direction + ' should list from A to Z');
        Assert.areEqual(new List<Integer>{ 2 }, mock.requestedPages);
      }
      Test.stopTest();
    }
  }

  /**
   * @description Scenario: the API answers with an error status (500), so the user gets a message that names the
   * status.
   */
  @IsTest
  static void getBreedPageFailsOnAnErrorStatus() {
    Test.setMock(HttpCalloutMock.class, new DogApiMock(500, '{}'));

    Assert.areEqual(
      'The Dog API answered with status 500. Please try again later.',
      errorMessageFromGetBreedPage(false)
    );
  }

  /**
   * @description Scenario: the API answers 200 but the body is not valid JSON, so the user gets a readable message
   * instead of a crash.
   */
  @IsTest
  static void getBreedPageFailsOnUnreadableJson() {
    Test.setMock(HttpCalloutMock.class, new DogApiMock(200, 'this is not json'));

    Assert.areEqual('The Dog API sent a response we could not read.', errorMessageFromGetBreedPage(false));
  }

  /**
   * @description Scenario: the API cannot be reached at all (timeout or network failure), so the user gets a short
   * message.
   */
  @IsTest
  static void getBreedPageFailsWhenTheApiIsUnreachable() {
    Test.setMock(HttpCalloutMock.class, new DogApiMock(0, null).unreachable());

    Assert.areEqual('Could not reach the Dog API. Please try again.', errorMessageFromGetBreedPage(false));
  }

  /**
   * @description Scenario: the API answers normally but the user has no access to Dog Breed records, so loading the
   * page fails with a readable message instead of a crash.
   */
  @IsTest
  static void getBreedPageFailsWithoutPermission() {
    Test.setMock(HttpCalloutMock.class, new DogApiMock(200, fixture('DogApiFirstPage')));
    User outsider = createUser(false);
    String message;

    System.runAs(outsider) {
      message = errorMessageFromGetBreedPage(false);
    }

    Assert.areEqual('You do not have permission to read Dog Breed records.', message);
  }

  /**
   * @description Scenario: of the API ids asked for, only the ones that already exist as records come back, each
   * with its record id. Run as a user who has the permission set, so the test does not depend on who runs it.
   */
  @IsTest
  static void getExistingRecordIdsReturnsOnlyBreedsThatExist() {
    System.runAs(manager()) {
      Dog_Breed__c akita = new Dog_Breed__c(Name = 'Akita', External_Id__c = 'api-1');
      Dog_Breed__c beagle = new Dog_Breed__c(Name = 'Beagle', External_Id__c = 'api-2');
      insert new List<Dog_Breed__c>{ akita, beagle };

      // "api-3" was never created, and "api-2" was not asked for
      Map<String, Id> found = DogBreedController.getExistingRecordIds(new List<String>{ 'api-1', 'api-3' });

      Assert.areEqual(1, found.size());
      Assert.areEqual(akita.Id, found.get('api-1'));
      Assert.isFalse(found.containsKey('api-3'), 'A breed that does not exist is not in the result');
    }
  }

  /**
   * @description Scenario: no ids (a missing list or an empty one) gives an empty result instead of an error.
   */
  @IsTest
  static void getExistingRecordIdsHandlesEmptyInput() {
    Assert.isTrue(DogBreedController.getExistingRecordIds(null).isEmpty());
    Assert.isTrue(DogBreedController.getExistingRecordIds(new List<String>()).isEmpty());
  }

  /**
   * @description Scenario: a user without the permission set may not read Dog Breed records, so they get a readable
   * message.
   */
  @IsTest
  static void getExistingRecordIdsFailsWithoutPermission() {
    User outsider = createUser(false);
    String message;

    System.runAs(outsider) {
      try {
        DogBreedController.getExistingRecordIds(new List<String>{ 'api-1' });
      } catch (AuraHandledException error) {
        message = error.getMessage();
      }
    }

    // If nothing was thrown, the message is still null and this assertion fails
    Assert.areEqual('You do not have permission to read Dog Breed records.', message);
  }

  /**
   * @description Scenario: two breeds that do not exist yet are created from their rows, with every field copied
   * (including the midpoints already worked out) and a missing value left empty.
   */
  @IsTest
  static void createBreedsCreatesRecordsFromRows() {
    // The second and third breeds of the saved page are not in the org; the first one is
    List<DogBreedController.BreedRow> rows = DogBreedController.parse(fixture('DogApiFirstPage')).breeds;
    List<DogBreedController.BreedRow> newRows = new List<DogBreedController.BreedRow>{ rows[1], rows[2] };

    System.runAs(manager()) {
      DogBreedController.ActionResult result = DogBreedController.createBreeds(newRows);

      Assert.areEqual(2, result.successCount);
      Assert.areEqual(0, result.failureCount);
      Assert.isTrue(result.errors.isEmpty());

      // The rounding breed has every field filled
      Dog_Breed__c rounding = [
        SELECT
          Name,
          Description__c,
          Average_Lifespan__c,
          Male_Average_Weight__c,
          Female_Average_Weight__c,
          Hypoallergenic__c,
          Origin__c
        FROM Dog_Breed__c
        WHERE External_Id__c = :rows[1].externalId
      ];
      Assert.areEqual('Sample Rounding Breed', rounding.Name);
      Assert.areEqual(rows[1].description, rounding.Description__c);
      Assert.areEqual(14.0, rounding.Average_Lifespan__c);
      Assert.areEqual(25.3, rounding.Male_Average_Weight__c);
      Assert.areEqual(21.5, rounding.Female_Average_Weight__c);
      Assert.isFalse(rounding.Hypoallergenic__c);
      Assert.areEqual('Portugal', rounding.Origin__c);

      // The sparse breed is saved with its missing values left empty
      Dog_Breed__c sparse = [
        SELECT Average_Lifespan__c, Origin__c
        FROM Dog_Breed__c
        WHERE External_Id__c = :rows[2].externalId
      ];
      Assert.isNull(sparse.Average_Lifespan__c);
      Assert.isNull(sparse.Origin__c);
    }
  }

  /**
   * @description Scenario: one of two breeds already exists (the Affenpinscher from the setup method). It is
   * reported as a failure with a plain message, and the other breed is still created.
   */
  @IsTest
  static void createBreedsReportsDuplicatesAndStillCreatesTheRest() {
    List<DogBreedController.BreedRow> rows = DogBreedController.parse(fixture('DogApiFirstPage')).breeds;
    List<DogBreedController.BreedRow> mixedRows = new List<DogBreedController.BreedRow>{ rows[0], rows[1] };

    System.runAs(manager()) {
      DogBreedController.ActionResult result = DogBreedController.createBreeds(mixedRows);

      Assert.areEqual(1, result.successCount);
      Assert.areEqual(1, result.failureCount);
      Assert.areEqual('Affenpinscher: already exists in the org', result.errors[0]);
      Assert.areEqual(
        1,
        [SELECT COUNT() FROM Dog_Breed__c WHERE External_Id__c = :rows[1].externalId],
        'The breed that was not a duplicate is created'
      );
    }
  }

  /**
   * @description Scenario: a name and a description longer than their fields are shortened to fit instead of
   * failing the row.
   */
  @IsTest
  static void createBreedsShortensTextThatIsTooLong() {
    DogBreedController.BreedRow row = new DogBreedController.BreedRow();
    row.externalId = 'long-text-breed';
    row.name = 'N'.repeat(100);
    row.description = 'D'.repeat(6000);

    System.runAs(manager()) {
      DogBreedController.ActionResult result = DogBreedController.createBreeds(
        new List<DogBreedController.BreedRow>{ row }
      );

      Assert.areEqual(1, result.successCount, 'The row is saved, not rejected');
      Dog_Breed__c saved = [SELECT Name, Description__c FROM Dog_Breed__c WHERE External_Id__c = 'long-text-breed'];
      Assert.areEqual(80, saved.Name.length(), 'The name fits its 80 characters');
      Assert.areEqual(5000, saved.Description__c.length(), 'The description fits its 5000 characters');
    }
  }

  /**
   * @description Scenario: a row without a name cannot be saved, since the name is required. It is reported as
   * failed with a label that says which row it was.
   */
  @IsTest
  static void createBreedsReportsABreedWithoutAName() {
    DogBreedController.BreedRow row = new DogBreedController.BreedRow();
    row.externalId = 'no-name-breed';

    System.runAs(manager()) {
      DogBreedController.ActionResult result = DogBreedController.createBreeds(
        new List<DogBreedController.BreedRow>{ row }
      );

      Assert.areEqual(0, result.successCount);
      Assert.areEqual(1, result.failureCount);
      Assert.isTrue(result.errors[0].startsWith('A breed without a name: '), 'The message says which row failed');
    }
  }

  /**
   * @description Scenario: a nameless row comes before a duplicate. Each failure must name its own row, which
   * proves the results are matched to the rows that were really sent, not to the original list positions.
   */
  @IsTest
  static void createBreedsKeepsFailuresMatchedToTheirRows() {
    DogBreedController.BreedRow nameless = new DogBreedController.BreedRow();
    nameless.externalId = 'no-name-breed';
    DogBreedController.BreedRow duplicate = DogBreedController.parse(fixture('DogApiFirstPage')).breeds[0];

    System.runAs(manager()) {
      DogBreedController.ActionResult result = DogBreedController.createBreeds(
        new List<DogBreedController.BreedRow>{ nameless, duplicate }
      );

      Assert.areEqual(0, result.successCount);
      Assert.areEqual(2, result.failureCount);
      Assert.areEqual('A breed without a name: the name is required', result.errors[0]);
      Assert.areEqual('Affenpinscher: already exists in the org', result.errors[1]);
    }
  }

  /**
   * @description Scenario: nothing to create (a missing list or an empty one) reports zero successes and zero
   * failures.
   */
  @IsTest
  static void createBreedsHandlesEmptyInput() {
    DogBreedController.ActionResult missing = DogBreedController.createBreeds(null);
    DogBreedController.ActionResult empty = DogBreedController.createBreeds(new List<DogBreedController.BreedRow>());

    Assert.areEqual(0, missing.successCount + missing.failureCount);
    Assert.areEqual(0, empty.successCount + empty.failureCount);
  }

  /**
   * @description Scenario: a user without the permission set may not create Dog Breed records, so the row is
   * reported as failed and nothing is saved.
   */
  @IsTest
  static void createBreedsFailsWithoutPermission() {
    DogBreedController.BreedRow row = DogBreedController.parse(fixture('DogApiFirstPage')).breeds[1];
    User outsider = createUser(false);
    DogBreedController.ActionResult result;

    System.runAs(outsider) {
      result = DogBreedController.createBreeds(new List<DogBreedController.BreedRow>{ row });
    }

    Assert.areEqual(0, result.successCount);
    Assert.areEqual(1, result.failureCount);
    Assert.areEqual(
      0,
      [SELECT COUNT() FROM Dog_Breed__c WHERE External_Id__c = :row.externalId],
      'Nothing is saved without permission'
    );
  }

  /**
   * @description Scenario: of three breeds, the two whose ids are given are deleted and the third is left alone.
   */
  @IsTest
  static void deleteBreedsDeletesTheGivenRecords() {
    System.runAs(manager()) {
      List<Dog_Breed__c> breeds = new List<Dog_Breed__c>{
        new Dog_Breed__c(Name = 'Akita', External_Id__c = 'api-d1'),
        new Dog_Breed__c(Name = 'Beagle', External_Id__c = 'api-d2'),
        new Dog_Breed__c(Name = 'Collie', External_Id__c = 'api-d3')
      };
      insert breeds;

      DogBreedController.ActionResult result = DogBreedController.deleteBreeds(
        new List<Id>{ breeds[0].Id, breeds[1].Id }
      );

      Assert.areEqual(2, result.successCount);
      Assert.areEqual(0, result.failureCount);
      List<Dog_Breed__c> remaining = [SELECT Name FROM Dog_Breed__c WHERE External_Id__c LIKE 'api-d%'];
      Assert.areEqual(1, remaining.size());
      Assert.areEqual('Collie', remaining[0].Name);
    }
  }

  /**
   * @description Scenario: the id of a record of another object is sent. It must not be deleted and must not count
   * as a result.
   */
  @IsTest
  static void deleteBreedsIgnoresIdsOfOtherObjects() {
    Account unrelated = new Account(Name = 'Not a breed');
    insert unrelated;

    System.runAs(manager()) {
      DogBreedController.ActionResult result = DogBreedController.deleteBreeds(new List<Id>{ unrelated.Id });

      Assert.areEqual(0, result.successCount);
      Assert.areEqual(0, result.failureCount);
    }
    Assert.areEqual(1, [SELECT COUNT() FROM Account WHERE Id = :unrelated.Id], 'The account is untouched');
  }

  /**
   * @description Scenario: the id belongs to a breed that was already deleted (for example by someone else), so
   * there is nothing to do and no error.
   */
  @IsTest
  static void deleteBreedsIgnoresIdsThatNoLongerExist() {
    System.runAs(manager()) {
      Dog_Breed__c gone = new Dog_Breed__c(Name = 'Gone', External_Id__c = 'api-gone');
      insert gone;
      delete gone;

      DogBreedController.ActionResult result = DogBreedController.deleteBreeds(new List<Id>{ gone.Id });

      Assert.areEqual(0, result.successCount);
      Assert.areEqual(0, result.failureCount);
    }
  }

  /**
   * @description Scenario: nothing to delete (a missing list or an empty one) reports zero successes and zero
   * failures.
   */
  @IsTest
  static void deleteBreedsHandlesEmptyInput() {
    DogBreedController.ActionResult missing = DogBreedController.deleteBreeds(null);
    DogBreedController.ActionResult empty = DogBreedController.deleteBreeds(new List<Id>());

    Assert.areEqual(0, missing.successCount + missing.failureCount);
    Assert.areEqual(0, empty.successCount + empty.failureCount);
  }

  /**
   * @description Scenario: a user without the permission set may not read or delete Dog Breed records, so they get
   * a readable message and the record stays.
   */
  @IsTest
  static void deleteBreedsFailsWithoutPermission() {
    Dog_Breed__c existing = [SELECT Id FROM Dog_Breed__c WHERE External_Id__c = :AFFENPINSCHER_ID LIMIT 1];
    User outsider = createUser(false);
    String message;

    System.runAs(outsider) {
      try {
        DogBreedController.deleteBreeds(new List<Id>{ existing.Id });
      } catch (AuraHandledException error) {
        message = error.getMessage();
      }
    }

    // If nothing was thrown, the message is still null and this assertion fails
    Assert.areEqual('You do not have permission to delete Dog Breed records.', message);
    Assert.areEqual(1, [SELECT COUNT() FROM Dog_Breed__c WHERE Id = :existing.Id], 'The record is still there');
  }

  /**
   * @description Scenario: a user who can read breeds but not delete them. The query works, the delete is refused
   * for that record, so it is reported as failed with the breed's name, and the record stays.
   */
  @IsTest
  static void deleteBreedsReportsRecordsTheUserMayNotDelete() {
    Dog_Breed__c existing = [SELECT Id FROM Dog_Breed__c WHERE External_Id__c = :AFFENPINSCHER_ID LIMIT 1];
    User viewer = createReadOnlyUser();
    DogBreedController.ActionResult result;

    System.runAs(viewer) {
      result = DogBreedController.deleteBreeds(new List<Id>{ existing.Id });
    }

    Assert.areEqual(0, result.successCount);
    Assert.areEqual(1, result.failureCount);
    Assert.isTrue(result.errors[0].startsWith('Affenpinscher: '), 'The message names the breed');
    Assert.areEqual(1, [SELECT COUNT() FROM Dog_Breed__c WHERE Id = :existing.Id], 'The record is still there');
  }

  /**
   * @description Scenario: a batch of 200 rows (the size Salesforce processes in one chunk) is created and then
   * deleted, each in a single call, proving the methods do not run a query or an operation per row.
   */
  @IsTest
  static void createAndDeleteBreedsHandleABatchOf200() {
    List<DogBreedController.BreedRow> rows = new List<DogBreedController.BreedRow>();
    for (Integer i = 0; i < 200; i++) {
      DogBreedController.BreedRow row = new DogBreedController.BreedRow();
      row.externalId = 'bulk-' + i;
      row.name = 'Bulk breed ' + i;
      rows.add(row);
    }

    System.runAs(manager()) {
      Assert.areEqual(200, DogBreedController.createBreeds(rows).successCount);

      Map<Id, Dog_Breed__c> created = new Map<Id, Dog_Breed__c>(
        [SELECT Id FROM Dog_Breed__c WHERE External_Id__c LIKE 'bulk-%']
      );
      Assert.areEqual(200, created.size());

      Assert.areEqual(200, DogBreedController.deleteBreeds(new List<Id>(created.keySet())).successCount);
      Assert.areEqual(0, [SELECT COUNT() FROM Dog_Breed__c WHERE External_Id__c LIKE 'bulk-%']);
    }
  }
}
