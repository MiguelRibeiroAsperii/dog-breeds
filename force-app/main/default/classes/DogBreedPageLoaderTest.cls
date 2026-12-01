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
      DogBreedPageLoader.load(1, direction, null);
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
      DogBreedPageLoader.load(badInput, 'asc', null);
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

      DogBreedController.BreedPage page = DogBreedPageLoader.load(2, direction, null);

      Assert.areEqual('Breed 011', page.breeds[0].name, 'Direction ' + direction + ' should list from A to Z');
      Assert.areEqual(new List<Integer>{ 2 }, mock.requestedPages, 'One callout: the API page itself');
    }
  }

  /**
   * @description Scenario: a direction that is neither "asc" nor "desc" is a mistake of the caller, so the user gets
   * a readable message instead of a guessed order.
   */
  @IsTest
  static void loadFailsOnAnUnknownDirection() {
    Assert.areEqual(
      String.format(System.Label.DogBreeds_SortDirectionInvalid, new List<Object>{ 'asc', 'desc' }),
      errorMessageFromLoad('sideways'),
      'An unknown direction gives a readable message'
    );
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
    DogBreedController.BreedPage page = DogBreedPageLoader.load(1, 'desc', null);
    Test.stopTest();

    Assert.areEqual(10, page.breeds.size(), 'A full page of ten breeds');
    Assert.areEqual('Breed 025', page.breeds[0].name, 'Z to A starts with the last breed');
    Assert.areEqual('Breed 016', page.breeds[9].name, 'The page ends with breed 16');
    Assert.areEqual(1, page.currentPage, 'The page asked for');
    Assert.areEqual(2, page.nextPage, 'Page 2 comes next');
    Assert.areEqual(3, page.lastPage, 'Three pages for 25 breeds');
    Assert.areEqual(25, page.totalRecords, 'The total number of breeds');
    Assert.areEqual(new List<Integer>{ 1, 2, 3 }, mock.requestedPages, 'Page 1 for the total, then API pages 2 and 3');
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
    DogBreedController.BreedPage page = DogBreedPageLoader.load(2, 'desc', null);
    Test.stopTest();

    Assert.areEqual(10, page.breeds.size(), 'A full page of ten breeds');
    Assert.areEqual('Breed 015', page.breeds[0].name, 'Page 2 starts with breed 15');
    Assert.areEqual('Breed 006', page.breeds[9].name, 'Page 2 ends with breed 6');
    Assert.areEqual(3, page.nextPage, 'Page 3 comes next');
    Assert.areEqual(new List<Integer>{ 1, 2 }, mock.requestedPages, 'API page 1 is reused, so two callouts');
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
    DogBreedController.BreedPage page = DogBreedPageLoader.load(3, 'desc', null);
    Test.stopTest();

    Assert.areEqual(5, page.breeds.size(), 'The last page holds the first five breeds');
    Assert.areEqual('Breed 005', page.breeds[0].name, 'The last page starts with breed 5');
    Assert.areEqual('Breed 001', page.breeds[4].name, 'The last page ends with breed 1');
    Assert.isNull(page.nextPage, 'The last page has no next page');
    Assert.areEqual(new List<Integer>{ 1 }, mock.requestedPages, 'One callout: the wanted breeds are on API page 1');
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
    DogBreedController.BreedPage page = DogBreedPageLoader.load(1, 'desc', null);
    Test.stopTest();

    Assert.areEqual(10, page.breeds.size(), 'A full page of ten breeds');
    Assert.areEqual('Breed 020', page.breeds[0].name, 'The page starts with breed 20');
    Assert.areEqual('Breed 011', page.breeds[9].name, 'The page ends with breed 11');
    Assert.areEqual(2, page.lastPage, 'Twenty breeds fill exactly two pages');
    Assert.areEqual(new List<Integer>{ 1, 2 }, mock.requestedPages, 'Page 1 for the total, then API page 2');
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
    DogBreedController.BreedPage page = DogBreedPageLoader.load(4, 'desc', null);
    Test.stopTest();

    Assert.isTrue(page.breeds.isEmpty(), 'There is nothing beyond the last page');
    Assert.areEqual(3, page.lastPage, 'The number of pages is still reported');
    Assert.isNull(page.nextPage, 'There is no page after this one');
    Assert.areEqual(new List<Integer>{ 1 }, mock.requestedPages, 'Only the callout for the total');
  }

  /**
   * @description Scenario: the API gives no paging block, so the total is unknown and the list cannot be cut from the
   * end. The user gets a readable message instead of a wrong page.
   */
  @IsTest
  static void loadDescendingFailsWhenTheTotalIsUnknown() {
    Test.setMock(HttpCalloutMock.class, new DogBreedTestSupport.DogApiMock(200, '{"data":[]}'));

    Assert.areEqual(
      System.Label.DogBreeds_TotalUnknown,
      errorMessageFromLoad('desc'),
      'A missing total gives a readable message'
    );
  }

  /**
   * @description Scenario: a search looks at every breed, not only at the first API page. Among 250 breeds, "199" is
   * found only on the third page of 100, and the whole list costs three callouts of 100 breeds each.
   */
  @IsTest
  static void loadSearchFindsBreedsOnEveryApiPage() {
    DogBreedTestSupport.PagedDogApiMock mock = new DogBreedTestSupport.PagedDogApiMock(250);
    Test.setMock(HttpCalloutMock.class, mock);

    DogBreedController.BreedPage page = DogBreedPageLoader.load(1, 'asc', 'breed 199');

    Assert.areEqual(1, page.breeds.size(), 'Only breed 199 matches');
    Assert.areEqual('Breed 199', page.breeds[0].name, 'The match comes from the third API page');
    Assert.areEqual(1, page.totalRecords, 'The total counts the matches, not the whole list');
    Assert.areEqual(1, page.lastPage, 'One page of matches');
    Assert.isNull(page.nextPage, 'There is no page after the only one');
    Assert.areEqual(new List<Integer>{ 1, 2, 3 }, mock.requestedPages, 'The whole list is read: three pages');
    Assert.areEqual(new List<Integer>{ 100, 100, 100 }, mock.requestedSizes, 'Every page asks for 100 breeds');
  }

  /**
   * @description Scenario: the matches are paged like any list. With 25 matches, page 2 holds matches 11 to 20 and
   * page 3 holds the last five and has no next page.
   */
  @IsTest
  static void loadSearchPagesTheMatches() {
    Test.setMock(HttpCalloutMock.class, new DogBreedTestSupport.PagedDogApiMock(25));

    DogBreedController.BreedPage second = DogBreedPageLoader.load(2, 'asc', 'breed');
    DogBreedController.BreedPage third = DogBreedPageLoader.load(3, 'asc', 'breed');

    Assert.areEqual(10, second.breeds.size(), 'Page 2 holds ten matches');
    Assert.areEqual('Breed 011', second.breeds[0].name, 'Page 2 starts with match 11');
    Assert.areEqual(3, second.nextPage, 'Page 3 comes after page 2');
    Assert.areEqual(3, second.lastPage, 'Three pages for 25 matches');
    Assert.areEqual(25, second.totalRecords, 'The total counts the matches');
    Assert.areEqual(5, third.breeds.size(), 'Page 3 holds the last five matches');
    Assert.areEqual('Breed 025', third.breeds[4].name, 'Page 3 ends with the last match');
    Assert.isNull(third.nextPage, 'There is no page after page 3');
  }

  /**
   * @description Scenario: a search sorted from Z to A shows the matches in reverse, so page 1 starts with the last
   * match.
   */
  @IsTest
  static void loadSearchCanBeSortedFromZToA() {
    Test.setMock(HttpCalloutMock.class, new DogBreedTestSupport.PagedDogApiMock(25));

    DogBreedController.BreedPage page = DogBreedPageLoader.load(1, 'desc', 'breed');

    Assert.areEqual(10, page.breeds.size(), 'A full page of ten matches');
    Assert.areEqual('Breed 025', page.breeds[0].name, 'Z to A starts with the last match');
    Assert.areEqual('Breed 016', page.breeds[9].name, 'The page ends with match 16');
    Assert.areEqual(25, page.totalRecords, 'The total counts every match');
  }

  /**
   * @description Scenario: nothing matches, so the page is empty but still has valid paging numbers: one page, no
   * next page, no matches.
   */
  @IsTest
  static void loadSearchWithoutMatchesReturnsAnEmptyPage() {
    Test.setMock(HttpCalloutMock.class, new DogBreedTestSupport.PagedDogApiMock(25));

    DogBreedController.BreedPage page = DogBreedPageLoader.load(1, 'asc', 'zzz');

    Assert.isTrue(page.breeds.isEmpty(), 'Nothing matches');
    Assert.areEqual(0, page.totalRecords, 'No matches in total');
    Assert.areEqual(1, page.currentPage, 'The page asked for');
    Assert.areEqual(1, page.lastPage, 'There is always at least one page');
    Assert.isNull(page.nextPage, 'There is no next page');
  }

  /**
   * @description Scenario: a page number beyond the last page of the matches returns an empty page instead of
   * failing, as an API page beyond the end does.
   */
  @IsTest
  static void loadSearchBeyondTheLastPageReturnsAnEmptyPage() {
    Test.setMock(HttpCalloutMock.class, new DogBreedTestSupport.PagedDogApiMock(25));

    DogBreedController.BreedPage page = DogBreedPageLoader.load(9, 'asc', 'breed');

    Assert.isTrue(page.breeds.isEmpty(), 'There is nothing beyond the last page');
    Assert.areEqual(9, page.currentPage, 'The page asked for is reported');
    Assert.areEqual(3, page.lastPage, 'Three pages of matches');
  }

  /**
   * @description Scenario: capitals do not matter, spaces around the text do not matter, and every word has to be
   * found: "  BREED 003 " finds one breed, "breed missing" finds none.
   */
  @IsTest
  static void loadSearchIgnoresCapitalsAndNeedsEveryWord() {
    Test.setMock(HttpCalloutMock.class, new DogBreedTestSupport.PagedDogApiMock(25));

    DogBreedController.BreedPage found = DogBreedPageLoader.load(1, 'asc', '  BREED 003 ');
    DogBreedController.BreedPage notFound = DogBreedPageLoader.load(1, 'asc', 'breed missing');

    Assert.areEqual(1, found.breeds.size(), 'Capitals and spaces around the text do not matter');
    Assert.areEqual('Breed 003', found.breeds[0].name, 'The match is breed 3');
    Assert.isTrue(notFound.breeds.isEmpty(), 'Every word has to be found');
  }

  /**
   * @description Scenario: the search looks only at the breed name. A word that appears only in the description or in
   * the origin finds nothing, and a breed without a name is never found by the word "null".
   */
  @IsTest
  static void loadSearchLooksOnlyAtTheName() {
    String body =
      '{"data":[' +
      '{"id":"a","attributes":{"name":"Akita","description":"Loyal guard dog","origin":{"country":"Japan"}}},' +
      '{"id":"b","attributes":{"name":"Beagle","description":"Merry hound","origin":{"country":"England"}}},' +
      '{"id":"c","attributes":{"description":"A breed whose name is missing"}}' +
      '],"meta":{"pagination":{"current":1,"records":3}}}';
    Test.setMock(HttpCalloutMock.class, new DogBreedTestSupport.DogApiMock(200, body));

    Assert.areEqual('Akita', DogBreedPageLoader.load(1, 'asc', 'AKITA').breeds[0].name, 'Found by name');
    Assert.isTrue(DogBreedPageLoader.load(1, 'asc', 'japan').breeds.isEmpty(), 'The origin is not searched');
    Assert.isTrue(DogBreedPageLoader.load(1, 'asc', 'hound').breeds.isEmpty(), 'The description is not searched');
    Assert.isTrue(DogBreedPageLoader.load(1, 'asc', 'null').breeds.isEmpty(), 'A missing name is not the word null');
  }

  /**
   * @description Scenario: an unknown direction is refused even when a search is given, and before any callout is
   * made.
   */
  @IsTest
  static void loadSearchFailsOnAnUnknownDirectionWithoutCallingTheApi() {
    DogBreedTestSupport.PagedDogApiMock mock = new DogBreedTestSupport.PagedDogApiMock(25);
    Test.setMock(HttpCalloutMock.class, mock);
    String message;

    try {
      DogBreedPageLoader.load(1, 'sideways', 'breed');
    } catch (AuraHandledException error) {
      message = error.getMessage();
    }

    Assert.areEqual(
      String.format(System.Label.DogBreeds_SortDirectionInvalid, new List<Object>{ 'asc', 'desc' }),
      message,
      'An unknown direction gives a readable message'
    );
    Assert.isTrue(mock.requestedPages.isEmpty(), 'No callout is made for a request that cannot be answered');
  }
}
