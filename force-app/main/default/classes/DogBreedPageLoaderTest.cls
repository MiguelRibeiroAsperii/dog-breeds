/**
 * @description Tests for DogBreedPageLoader. The fake Dog APIs (DogApiMock and PagedDogApiMock) stand in for the
 * real one; the paged one serves a generated list and remembers which pages were asked for, so the tests can check
 * how many callouts a page costs. The loader never touches the org's data, so there is no setup method.
 */
@SuppressWarnings('PMD.ApexUnitTestClassShouldHaveRunAs')
@IsTest
private class DogBreedPageLoaderTest {
  /**
   * @description Calls load with a sort direction that is not valid and returns the error message it throws; fails
   * the test if nothing is thrown.
   * @param direction The sort direction to try
   * @return The message of the exception that load threw
   */
  private static String errorMessageFromLoad(String direction) {
    String message;
    try {
      DogBreedPageLoader.load(1, direction);
    } catch (AuraHandledException error) {
      message = error.getMessage();
    }

    // If nothing was thrown, the message is still null and this assertion fails
    Assert.isNotNull(message, 'load should have thrown an exception');
    return message;
  }

  /**
   * @description Scenario: a page number that is missing, zero or negative is not valid, so page 1 is requested
   * instead.
   */
  @IsTest
  static void loadFallsBackToPageOneForBadInput() {
    DogBreedTestSupport.PagedDogApiMock mock = new DogBreedTestSupport.PagedDogApiMock(25);
    Test.setMock(HttpCalloutMock.class, mock);

    // Missing, zero and negative page numbers all ask for page 1
    for (Integer badInput : new List<Integer>{ null, 0, -5 }) {
      DogBreedPageLoader.load(badInput, 'asc');
    }

    Assert.areEqual(new List<Integer>{ 1, 1, 1 }, mock.requestedPages, 'Every bad input asks for page 1');
  }

  /**
   * @description Scenario: a missing or empty direction counts as A to Z, which is the order of the API, so page 2 is
   * simply API page 2 and one callout is made. An explicit "asc" behaves the same way.
   */
  @IsTest
  static void loadWithoutADirectionIsAscending() {
    for (String direction : new List<String>{ null, '', 'asc' }) {
      DogBreedTestSupport.PagedDogApiMock mock = new DogBreedTestSupport.PagedDogApiMock(25);
      Test.setMock(HttpCalloutMock.class, mock);

      DogBreedController.BreedPage page = DogBreedPageLoader.load(2, direction);

      Assert.areEqual('Breed 011', page.breeds[0].name, 'Direction ' + direction + ' should list from A to Z');
      Assert.areEqual(new List<Integer>{ 2 }, mock.requestedPages);
    }
  }

  /**
   * @description Scenario: a direction that is neither "asc" nor "desc" is a mistake of the caller, so the user gets
   * a readable message instead of a guessed order.
   */
  @IsTest
  static void loadFailsOnAnUnknownDirection() {
    Assert.areEqual('The sort direction must be "asc" or "desc".', errorMessageFromLoad('sideways'));
  }

  /**
   * @description Scenario: the list read from Z to A starts with the end of the A to Z list, reversed. With 25 breeds,
   * page 1 holds breeds 25 down to 16. They sit on API pages 2 and 3, so three callouts are made: page 1 to learn the
   * total, then pages 2 and 3.
   */
  @IsTest
  static void loadDescendingStartsFromTheEndOfTheList() {
    DogBreedTestSupport.PagedDogApiMock mock = new DogBreedTestSupport.PagedDogApiMock(25);
    Test.setMock(HttpCalloutMock.class, mock);

    Test.startTest();
    DogBreedController.BreedPage page = DogBreedPageLoader.load(1, 'desc');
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

  /**
   * @description Scenario: a page in the middle of the Z to A list. Page 2 of 25 breeds holds breeds 15 down to 6,
   * which sit on API pages 1 and 2, and page 1 is reused, so only two callouts are made.
   */
  @IsTest
  static void loadDescendingBuildsAPageInTheMiddle() {
    DogBreedTestSupport.PagedDogApiMock mock = new DogBreedTestSupport.PagedDogApiMock(25);
    Test.setMock(HttpCalloutMock.class, mock);

    Test.startTest();
    DogBreedController.BreedPage page = DogBreedPageLoader.load(2, 'desc');
    Test.stopTest();

    Assert.areEqual(10, page.breeds.size());
    Assert.areEqual('Breed 015', page.breeds[0].name);
    Assert.areEqual('Breed 006', page.breeds[9].name);
    Assert.areEqual(3, page.nextPage);
    Assert.areEqual(new List<Integer>{ 1, 2 }, mock.requestedPages);
  }

  /**
   * @description Scenario: the last page of the Z to A list holds the first breeds of the A to Z list, reversed, and
   * is shorter than the others. Page 3 of 25 breeds holds breeds 5 down to 1, all on API page 1, so one callout is
   * enough and there is no next page.
   */
  @IsTest
  static void loadDescendingEndsWithTheStartOfTheList() {
    DogBreedTestSupport.PagedDogApiMock mock = new DogBreedTestSupport.PagedDogApiMock(25);
    Test.setMock(HttpCalloutMock.class, mock);

    Test.startTest();
    DogBreedController.BreedPage page = DogBreedPageLoader.load(3, 'desc');
    Test.stopTest();

    Assert.areEqual(5, page.breeds.size());
    Assert.areEqual('Breed 005', page.breeds[0].name);
    Assert.areEqual('Breed 001', page.breeds[4].name);
    Assert.isNull(page.nextPage, 'The last page has no next page');
    Assert.areEqual(new List<Integer>{ 1 }, mock.requestedPages);
  }

  /**
   * @description Scenario: the number of breeds fills whole pages (20 breeds, 10 per page). Page 1 of the Z to A list
   * holds breeds 20 down to 11, which are exactly API page 2, so no breed is lost or repeated at the boundary.
   */
  @IsTest
  static void loadDescendingHandlesAListThatFillsWholePages() {
    DogBreedTestSupport.PagedDogApiMock mock = new DogBreedTestSupport.PagedDogApiMock(20);
    Test.setMock(HttpCalloutMock.class, mock);

    Test.startTest();
    DogBreedController.BreedPage page = DogBreedPageLoader.load(1, 'desc');
    Test.stopTest();

    Assert.areEqual(10, page.breeds.size());
    Assert.areEqual('Breed 020', page.breeds[0].name);
    Assert.areEqual('Breed 011', page.breeds[9].name);
    Assert.areEqual(2, page.lastPage);
    Assert.areEqual(new List<Integer>{ 1, 2 }, mock.requestedPages);
  }

  /**
   * @description Scenario: a page past the end of the Z to A list is empty and costs no extra callout; it still
   * reports how many pages there are.
   */
  @IsTest
  static void loadDescendingBeyondTheEndIsEmpty() {
    DogBreedTestSupport.PagedDogApiMock mock = new DogBreedTestSupport.PagedDogApiMock(25);
    Test.setMock(HttpCalloutMock.class, mock);

    Test.startTest();
    DogBreedController.BreedPage page = DogBreedPageLoader.load(4, 'desc');
    Test.stopTest();

    Assert.isTrue(page.breeds.isEmpty(), 'There is nothing beyond the last page');
    Assert.areEqual(3, page.lastPage);
    Assert.isNull(page.nextPage);
    Assert.areEqual(new List<Integer>{ 1 }, mock.requestedPages);
  }

  /**
   * @description Scenario: the API gives no paging block, so the total is unknown and the list cannot be cut from the
   * end. The user gets a readable message instead of a wrong page.
   */
  @IsTest
  static void loadDescendingFailsWhenTheTotalIsUnknown() {
    Test.setMock(HttpCalloutMock.class, new DogBreedTestSupport.DogApiMock(200, '{"data":[]}'));

    Assert.areEqual(
      'The Dog API did not say how many breeds it has, so the list cannot be sorted Z to A.',
      errorMessageFromLoad('desc')
    );
  }
}
