/**
 * @description Tests for DogBreedController. The controller only passes the work on, so these tests check that the
 * pieces are connected: the page comes back in the chosen order with the "In org" information filled in, and the
 * create, delete and lookup methods reach the records class. The detailed behaviour is tested next to each class
 * (DogApiClientTest, DogBreedPageLoaderTest, DogBreedRepositoryTest). The callout is never real: a fake Dog API
 * answers.
 */
@SuppressWarnings('PMD.ApexUnitTestClassShouldHaveRunAs')
@IsTest
private class DogBreedControllerTest {
  /**
   * @description Runs once before the tests: the standard test data (the manager user and one existing breed)
   */
  @TestSetup
  static void createTestData() {
    DogBreedTestSupport.createStandardData();
  }

  /**
   * @description Calls getBreedPage and returns the error message it throws; fails the test if nothing is thrown.
   * The callout runs inside startTest and stopTest because the setup method's data would otherwise block it.
   * @return The message of the exception that getBreedPage threw
   */
  private static String errorMessageFromGetBreedPage() {
    String message;
    Test.startTest();
    try {
      DogBreedController.getBreedPage(1, 'asc', null);
    } catch (AuraHandledException error) {
      message = error.getMessage();
    }
    Test.stopTest();

    // If nothing was thrown, the message is still null and this assertion fails
    Assert.isNotNull(message, 'getBreedPage should have thrown an exception');
    return message;
  }

  /**
   * @description Scenario: the API answers normally (status 200), so getBreedPage returns the parsed page.
   */
  @IsTest
  static void getBreedPageReturnsTheParsedPage() {
    Test.setMock(
      HttpCalloutMock.class,
      new DogBreedTestSupport.DogApiMock(200, DogBreedTestSupport.fixture('DogApiFirstPage'))
    );

    System.runAs(DogBreedTestSupport.manager()) {
      // The callout runs inside startTest and stopTest so the setup data does not block it
      Test.startTest();
      DogBreedController.BreedPage page = DogBreedController.getBreedPage(1, 'asc', null);
      Test.stopTest();

      Assert.areEqual(3, page.breeds.size());
      Assert.areEqual(1, page.currentPage);
      Assert.areEqual(2, page.nextPage);
    }
  }

  /**
   * @description Scenario: one breed of the page (the Affenpinscher, created in the setup method) already exists in
   * the org. Its row carries the record id; the breeds that do not exist have none.
   */
  @IsTest
  static void getBreedPageMarksBreedsThatAlreadyExist() {
    Test.setMock(
      HttpCalloutMock.class,
      new DogBreedTestSupport.DogApiMock(200, DogBreedTestSupport.fixture('DogApiFirstPage'))
    );
    Dog_Breed__c existing = [
      SELECT Id
      FROM Dog_Breed__c
      WHERE External_Id__c = :DogBreedTestSupport.AFFENPINSCHER_ID
      LIMIT 1
    ];

    System.runAs(DogBreedTestSupport.manager()) {
      Test.startTest();
      DogBreedController.BreedPage page = DogBreedController.getBreedPage(1, 'asc', null);
      Test.stopTest();

      Assert.areEqual(existing.Id, page.breeds[0].recordId, 'An existing breed carries its record id');
      Assert.isNull(page.breeds[1].recordId, 'A breed that is not in the org has no record id');
      Assert.isNull(page.breeds[2].recordId, 'A breed that is not in the org has no record id');
    }
  }

  /**
   * @description Scenario: the rows of a Z to A page get their record id like the rows of any other page. Breed 25
   * exists in the org, so the first row of page 1 carries its record id and the next row has none.
   */
  @IsTest
  static void getBreedPageDescendingMarksBreedsThatAlreadyExist() {
    Test.setMock(HttpCalloutMock.class, new DogBreedTestSupport.PagedDogApiMock(25));

    System.runAs(DogBreedTestSupport.manager()) {
      Dog_Breed__c existing = new Dog_Breed__c(Name = 'Breed 025', External_Id__c = 'id-25');
      insert existing;

      Test.startTest();
      DogBreedController.BreedPage page = DogBreedController.getBreedPage(1, 'desc', null);
      Test.stopTest();

      Assert.areEqual(existing.Id, page.breeds[0].recordId, 'An existing breed carries its record id');
      Assert.isNull(page.breeds[1].recordId, 'A breed that is not in the org has no record id');
    }
  }

  /**
   * @description Scenario: the API answers normally but the user has no access to Dog Breed records, so loading the
   * page fails with a readable message instead of a crash.
   */
  @IsTest
  static void getBreedPageFailsWithoutPermission() {
    Test.setMock(
      HttpCalloutMock.class,
      new DogBreedTestSupport.DogApiMock(200, DogBreedTestSupport.fixture('DogApiFirstPage'))
    );
    User outsider = DogBreedTestSupport.createOutsider();
    String message;

    System.runAs(outsider) {
      message = errorMessageFromGetBreedPage();
    }

    Assert.areEqual('You do not have permission to read Dog Breed records.', message);
  }

  /**
   * @description Scenario: of the API ids asked for, only the ones that already exist come back, and a missing list
   * counts as an empty one.
   */
  @IsTest
  static void getExistingRecordIdsReturnsOnlyBreedsThatExist() {
    System.runAs(DogBreedTestSupport.manager()) {
      Dog_Breed__c akita = new Dog_Breed__c(Name = 'Akita', External_Id__c = 'api-1');
      insert akita;

      Map<String, Id> found = DogBreedController.getExistingRecordIds(new List<String>{ 'api-1', 'api-3' });

      Assert.areEqual(1, found.size());
      Assert.areEqual(akita.Id, found.get('api-1'));
      Assert.isTrue(DogBreedController.getExistingRecordIds(null).isEmpty(), 'A missing list gives an empty result');
    }
  }

  /**
   * @description Scenario: a row is sent to createBreeds and a record is created from it.
   */
  @IsTest
  static void createBreedsReachesTheRecordsClass() {
    DogBreedController.BreedRow row = new DogBreedController.BreedRow();
    row.externalId = 'controller-create';
    row.name = 'Controller breed';

    System.runAs(DogBreedTestSupport.manager()) {
      DogBreedController.ActionResult result = DogBreedController.createBreeds(
        new List<DogBreedController.BreedRow>{ row }
      );

      Assert.areEqual(1, result.successCount);
      Assert.areEqual(1, [SELECT COUNT() FROM Dog_Breed__c WHERE External_Id__c = 'controller-create']);
    }
  }

  /**
   * @description Scenario: the id of an existing record is sent to deleteBreeds and the record is deleted.
   */
  @IsTest
  static void deleteBreedsReachesTheRecordsClass() {
    Dog_Breed__c existing = [
      SELECT Id
      FROM Dog_Breed__c
      WHERE External_Id__c = :DogBreedTestSupport.AFFENPINSCHER_ID
      LIMIT 1
    ];

    System.runAs(DogBreedTestSupport.manager()) {
      DogBreedController.ActionResult result = DogBreedController.deleteBreeds(new List<Id>{ existing.Id });

      Assert.areEqual(1, result.successCount);
      Assert.areEqual(0, [SELECT COUNT() FROM Dog_Breed__c WHERE Id = :existing.Id]);
    }
  }

  /**
   * @description Scenario: a search reaches the loader and its rows get their record id like any other page. Breed 3
   * exists in the org, so the one match carries its record id.
   */
  @IsTest
  static void getBreedPageWithASearchMarksBreedsThatAlreadyExist() {
    Test.setMock(HttpCalloutMock.class, new DogBreedTestSupport.PagedDogApiMock(25));

    System.runAs(DogBreedTestSupport.manager()) {
      Dog_Breed__c existing = new Dog_Breed__c(Name = 'Breed 003', External_Id__c = 'id-3');
      insert existing;

      Test.startTest();
      DogBreedController.BreedPage page = DogBreedController.getBreedPage(1, 'asc', 'breed 003');
      Test.stopTest();

      Assert.areEqual(1, page.breeds.size());
      Assert.areEqual(existing.Id, page.breeds[0].recordId, 'An existing breed carries its record id');
      Assert.areEqual(1, page.totalRecords);
    }
  }
}
