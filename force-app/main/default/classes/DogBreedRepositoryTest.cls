/**
 * @description Tests for DogBreedRepository. They run as a user who has the Dog Breed permission set (or as users who
 * do not, for the permission tests), so they do not depend on who runs them.
 */
@SuppressWarnings('PMD.ApexUnitTestClassShouldHaveRunAs')
@IsTest
private class DogBreedRepositoryTest {
  /**
   * @description Runs once before the tests: the standard test data (the manager user and one existing breed)
   */
  @TestSetup
  static void createTestData() {
    DogBreedTestSupport.createStandardData();
  }

  /**
   * @description Scenario: of the API ids asked for, only the ones that already exist as records come back, each
   * with its record id.
   */
  @IsTest
  static void findExistingReturnsOnlyBreedsThatExist() {
    System.runAs(DogBreedTestSupport.manager()) {
      Dog_Breed__c akita = new Dog_Breed__c(Name = 'Akita', External_Id__c = 'api-1');
      Dog_Breed__c beagle = new Dog_Breed__c(Name = 'Beagle', External_Id__c = 'api-2');
      insert new List<Dog_Breed__c>{ akita, beagle };

      // "api-3" was never created, and "api-2" was not asked for
      Map<String, Id> found = DogBreedRepository.findExisting(new Set<String>{ 'api-1', 'api-3' });

      Assert.areEqual(1, found.size(), 'Only the breed that exists and was asked for');
      Assert.areEqual(akita.Id, found.get('api-1'), 'The breed comes back with its record id');
      Assert.isFalse(found.containsKey('api-3'), 'A breed that does not exist is not in the result');
    }
  }

  /**
   * @description Scenario: no ids gives an empty result without a query.
   */
  @IsTest
  static void findExistingHandlesEmptyInput() {
    Assert.isTrue(DogBreedRepository.findExisting(new Set<String>()).isEmpty(), 'No ids, no result');
  }

  /**
   * @description Scenario: a user without the permission set may not read Dog Breed records, so they get a readable
   * message.
   */
  @IsTest
  static void findExistingFailsWithoutPermission() {
    User outsider = DogBreedTestSupport.createOutsider();
    String message;

    System.runAs(outsider) {
      try {
        DogBreedRepository.findExisting(new Set<String>{ 'api-1' });
      } catch (AuraHandledException error) {
        message = error.getMessage();
      }
    }

    // If nothing was thrown, the message is still null and this assertion fails
    Assert.areEqual(System.Label.DogBreeds_NoReadPermission, message, 'A user without access gets a readable message');
  }

  /**
   * @description Scenario: one breed of the page (the Affenpinscher, created in the setup method) already exists in
   * the org. Its row carries the record id; the breeds that do not exist have none.
   */
  @IsTest
  static void markExistingBreedsFillsTheRecordIdOfBreedsThatExist() {
    Dog_Breed__c existing = [
      SELECT Id
      FROM Dog_Breed__c
      WHERE External_Id__c = :DogBreedTestSupport.AFFENPINSCHER_ID
      LIMIT 1
    ];
    DogBreedTypes.BreedPage page = DogApiClient.parse(DogBreedTestSupport.fixture('DogApiFirstPage'));

    System.runAs(DogBreedTestSupport.manager()) {
      DogBreedRepository.markExistingBreeds(page);

      Assert.areEqual(existing.Id, page.breeds[0].recordId, 'An existing breed carries its record id');
      Assert.isNull(page.breeds[1].recordId, 'A breed that is not in the org has no record id');
      Assert.isNull(page.breeds[2].recordId, 'A breed that is not in the org has no record id');
    }
  }

  /**
   * @description Scenario: two breeds that do not exist yet are created from their rows, with every field copied
   * (including the midpoints already worked out) and a missing value left empty.
   */
  @IsTest
  static void createBreedsCreatesRecordsFromRows() {
    // The second and third breeds of the saved page are not in the org; the first one is
    List<DogBreedTypes.BreedRow> rows = DogApiClient.parse(DogBreedTestSupport.fixture('DogApiFirstPage')).breeds;
    List<DogBreedTypes.BreedRow> newRows = new List<DogBreedTypes.BreedRow>{ rows[1], rows[2] };

    System.runAs(DogBreedTestSupport.manager()) {
      DogBreedTypes.ActionResult result = DogBreedRepository.createBreeds(newRows);

      Assert.areEqual(2, result.successCount, 'Both rows are created');
      Assert.areEqual(0, result.failureCount, 'No row fails');
      Assert.isTrue(result.errors.isEmpty(), 'There is no reason to report');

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
      Assert.areEqual('Sample Rounding Breed', rounding.Name, 'The name is saved');
      Assert.areEqual(rows[1].description, rounding.Description__c, 'The description is saved');
      Assert.areEqual(14.0, rounding.Average_Lifespan__c, 'The lifespan midpoint is saved');
      Assert.areEqual(25.3, rounding.Male_Average_Weight__c, 'The male weight midpoint is saved');
      Assert.areEqual(21.5, rounding.Female_Average_Weight__c, 'The female weight midpoint is saved');
      Assert.isFalse(rounding.Hypoallergenic__c, 'The hypoallergenic flag is saved');
      Assert.areEqual('Portugal', rounding.Origin__c, 'The country of origin is saved');

      // The sparse breed is saved with its missing values left empty
      Dog_Breed__c sparse = [
        SELECT Average_Lifespan__c, Origin__c
        FROM Dog_Breed__c
        WHERE External_Id__c = :rows[2].externalId
      ];
      Assert.isNull(sparse.Average_Lifespan__c, 'A missing lifespan stays empty');
      Assert.isNull(sparse.Origin__c, 'A missing origin stays empty');
    }
  }

  /**
   * @description Scenario: one of two breeds already exists (the Affenpinscher from the setup method). It is
   * reported as a failure with a plain message, and the other breed is still created.
   */
  @IsTest
  static void createBreedsReportsDuplicatesAndStillCreatesTheRest() {
    List<DogBreedTypes.BreedRow> rows = DogApiClient.parse(DogBreedTestSupport.fixture('DogApiFirstPage')).breeds;
    List<DogBreedTypes.BreedRow> mixedRows = new List<DogBreedTypes.BreedRow>{ rows[0], rows[1] };

    System.runAs(DogBreedTestSupport.manager()) {
      DogBreedTypes.ActionResult result = DogBreedRepository.createBreeds(mixedRows);

      Assert.areEqual(1, result.successCount, 'The breed that is not a duplicate is created');
      Assert.areEqual(1, result.failureCount, 'The duplicate is reported as failed');
      Assert.areEqual(
        String.format(
          System.Label.DogBreeds_RowFailure,
          new List<Object>{ 'Affenpinscher', System.Label.DogBreeds_AlreadyExists }
        ),
        result.errors[0],
        'The duplicate is named, with a plain reason'
      );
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
    DogBreedTypes.BreedRow row = new DogBreedTypes.BreedRow();
    row.externalId = 'long-text-breed';
    row.name = 'N'.repeat(100);
    row.description = 'D'.repeat(6000);

    System.runAs(DogBreedTestSupport.manager()) {
      DogBreedTypes.ActionResult result = DogBreedRepository.createBreeds(new List<DogBreedTypes.BreedRow>{ row });

      Assert.areEqual(1, result.successCount, 'The row is saved, not rejected');
      Dog_Breed__c saved = [SELECT Name, Description__c FROM Dog_Breed__c WHERE External_Id__c = 'long-text-breed'];
      Assert.areEqual(
        Dog_Breed__c.Name.getDescribe().getLength(),
        saved.Name.length(),
        'The name is cut to the length of its field'
      );
      Assert.areEqual(
        Dog_Breed__c.Description__c.getDescribe().getLength(),
        saved.Description__c.length(),
        'The description is cut to the length of its field'
      );
    }
  }

  /**
   * @description Scenario: a row without a name cannot be saved, since the name is required. It is reported as
   * failed with a label that says which row it was.
   */
  @IsTest
  static void createBreedsReportsABreedWithoutAName() {
    DogBreedTypes.BreedRow row = new DogBreedTypes.BreedRow();
    row.externalId = 'no-name-breed';

    System.runAs(DogBreedTestSupport.manager()) {
      DogBreedTypes.ActionResult result = DogBreedRepository.createBreeds(new List<DogBreedTypes.BreedRow>{ row });

      Assert.areEqual(0, result.successCount, 'Nothing is created');
      Assert.areEqual(1, result.failureCount, 'The nameless row is reported as failed');
      Assert.isTrue(
        result.errors[0]
          .startsWith(
            String.format(
              System.Label.DogBreeds_RowFailure,
              new List<Object>{ System.Label.DogBreeds_NamelessBreed, '' }
            )
          ),
        'The message says which row failed'
      );
    }
  }

  /**
   * @description Scenario: a nameless row comes before a duplicate. Each failure must name its own row, which
   * proves the results are matched to the rows that were really sent, not to the original list positions.
   */
  @IsTest
  static void createBreedsKeepsFailuresMatchedToTheirRows() {
    DogBreedTypes.BreedRow nameless = new DogBreedTypes.BreedRow();
    nameless.externalId = 'no-name-breed';
    DogBreedTypes.BreedRow duplicate = DogApiClient.parse(DogBreedTestSupport.fixture('DogApiFirstPage')).breeds[0];

    System.runAs(DogBreedTestSupport.manager()) {
      DogBreedTypes.ActionResult result = DogBreedRepository.createBreeds(
        new List<DogBreedTypes.BreedRow>{ nameless, duplicate }
      );

      Assert.areEqual(0, result.successCount, 'Nothing is created');
      Assert.areEqual(2, result.failureCount, 'Both rows are reported as failed');
      Assert.areEqual(
        String.format(
          System.Label.DogBreeds_RowFailure,
          new List<Object>{ System.Label.DogBreeds_NamelessBreed, System.Label.DogBreeds_NameRequired }
        ),
        result.errors[0],
        'The first reason belongs to the nameless row'
      );
      Assert.areEqual(
        String.format(
          System.Label.DogBreeds_RowFailure,
          new List<Object>{ 'Affenpinscher', System.Label.DogBreeds_AlreadyExists }
        ),
        result.errors[1],
        'The second reason belongs to the duplicate'
      );
    }
  }

  /**
   * @description Scenario: nothing to create (a missing list or an empty one) reports zero successes and zero
   * failures.
   */
  @IsTest
  static void createBreedsHandlesEmptyInput() {
    DogBreedTypes.ActionResult missing = DogBreedRepository.createBreeds(null);
    DogBreedTypes.ActionResult empty = DogBreedRepository.createBreeds(new List<DogBreedTypes.BreedRow>());

    Assert.areEqual(0, missing.successCount + missing.failureCount, 'A missing list changes nothing');
    Assert.areEqual(0, empty.successCount + empty.failureCount, 'An empty list changes nothing');
  }

  /**
   * @description Scenario: a user without the permission set may not create Dog Breed records, so the row is
   * reported as failed and nothing is saved.
   */
  @IsTest
  static void createBreedsFailsWithoutPermission() {
    DogBreedTypes.BreedRow row = DogApiClient.parse(DogBreedTestSupport.fixture('DogApiFirstPage')).breeds[1];
    User outsider = DogBreedTestSupport.createOutsider();
    DogBreedTypes.ActionResult result;

    System.runAs(outsider) {
      result = DogBreedRepository.createBreeds(new List<DogBreedTypes.BreedRow>{ row });
    }

    Assert.areEqual(0, result.successCount, 'Nothing is created without permission');
    Assert.areEqual(1, result.failureCount, 'The row is reported as failed');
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
    System.runAs(DogBreedTestSupport.manager()) {
      List<Dog_Breed__c> breeds = new List<Dog_Breed__c>{
        new Dog_Breed__c(Name = 'Akita', External_Id__c = 'api-d1'),
        new Dog_Breed__c(Name = 'Beagle', External_Id__c = 'api-d2'),
        new Dog_Breed__c(Name = 'Collie', External_Id__c = 'api-d3')
      };
      insert breeds;

      DogBreedTypes.ActionResult result = DogBreedRepository.deleteBreeds(new List<Id>{ breeds[0].Id, breeds[1].Id });

      Assert.areEqual(2, result.successCount, 'Both given records are deleted');
      Assert.areEqual(0, result.failureCount, 'No record fails');
      List<Dog_Breed__c> remaining = [SELECT Name FROM Dog_Breed__c WHERE External_Id__c LIKE 'api-d%'];
      Assert.areEqual(1, remaining.size(), 'Only the record not asked for remains');
      Assert.areEqual('Collie', remaining[0].Name, 'The remaining record is the third one');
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

    System.runAs(DogBreedTestSupport.manager()) {
      DogBreedTypes.ActionResult result = DogBreedRepository.deleteBreeds(new List<Id>{ unrelated.Id });

      Assert.areEqual(0, result.successCount, 'An id of another object deletes nothing');
      Assert.areEqual(0, result.failureCount, 'An id of another object is not a failure');
    }
    Assert.areEqual(1, [SELECT COUNT() FROM Account WHERE Id = :unrelated.Id], 'The account is untouched');
  }

  /**
   * @description Scenario: the id belongs to a breed that was already deleted (for example by someone else), so
   * there is nothing to do and no error.
   */
  @IsTest
  static void deleteBreedsIgnoresIdsThatNoLongerExist() {
    System.runAs(DogBreedTestSupport.manager()) {
      Dog_Breed__c gone = new Dog_Breed__c(Name = 'Gone', External_Id__c = 'api-gone');
      insert gone;
      delete gone;

      DogBreedTypes.ActionResult result = DogBreedRepository.deleteBreeds(new List<Id>{ gone.Id });

      Assert.areEqual(0, result.successCount, 'A record that no longer exists deletes nothing');
      Assert.areEqual(0, result.failureCount, 'A record that no longer exists is not a failure');
    }
  }

  /**
   * @description Scenario: nothing to delete (a missing list or an empty one) reports zero successes and zero
   * failures.
   */
  @IsTest
  static void deleteBreedsHandlesEmptyInput() {
    DogBreedTypes.ActionResult missing = DogBreedRepository.deleteBreeds(null);
    DogBreedTypes.ActionResult empty = DogBreedRepository.deleteBreeds(new List<Id>());

    Assert.areEqual(0, missing.successCount + missing.failureCount, 'A missing list changes nothing');
    Assert.areEqual(0, empty.successCount + empty.failureCount, 'An empty list changes nothing');
  }

  /**
   * @description Scenario: a user without the permission set may not read or delete Dog Breed records, so they get
   * a readable message and the record stays.
   */
  @IsTest
  static void deleteBreedsFailsWithoutPermission() {
    Dog_Breed__c existing = [
      SELECT Id
      FROM Dog_Breed__c
      WHERE External_Id__c = :DogBreedTestSupport.AFFENPINSCHER_ID
      LIMIT 1
    ];
    User outsider = DogBreedTestSupport.createOutsider();
    String message;

    System.runAs(outsider) {
      try {
        DogBreedRepository.deleteBreeds(new List<Id>{ existing.Id });
      } catch (AuraHandledException error) {
        message = error.getMessage();
      }
    }

    // If nothing was thrown, the message is still null and this assertion fails
    Assert.areEqual(
      System.Label.DogBreeds_NoDeletePermission,
      message,
      'A user without access gets a readable message'
    );
    Assert.areEqual(1, [SELECT COUNT() FROM Dog_Breed__c WHERE Id = :existing.Id], 'The record is still there');
  }

  /**
   * @description Scenario: a manager deletes a breed that another manager created. Public read/write sharing lets
   * everyone edit any breed but delete only their own, so this works only because the permission set grants Modify
   * All on Dog Breed records.
   */
  @IsTest
  static void deleteBreedsDeletesABreedAnotherManagerCreated() {
    // Created by the manager of the standard data, who owns it
    Dog_Breed__c existing = [
      SELECT Id
      FROM Dog_Breed__c
      WHERE External_Id__c = :DogBreedTestSupport.AFFENPINSCHER_ID
      LIMIT 1
    ];
    User otherManager = DogBreedTestSupport.createOtherManager();
    DogBreedTypes.ActionResult result;

    System.runAs(otherManager) {
      result = DogBreedRepository.deleteBreeds(new List<Id>{ existing.Id });
    }

    Assert.areEqual(1, result.successCount, 'A manager can delete a breed another manager created');
    Assert.areEqual(0, result.failureCount, 'Nothing is reported as failed');
    Assert.areEqual(0, [SELECT COUNT() FROM Dog_Breed__c WHERE Id = :existing.Id], 'The record is gone');
  }

  /**
   * @description Scenario: a user who can read breeds but not delete them. The query works, the delete is refused
   * for that record, so it is reported as failed with the breed's name, and the record stays.
   */
  @IsTest
  static void deleteBreedsReportsRecordsTheUserMayNotDelete() {
    Dog_Breed__c existing = [
      SELECT Id
      FROM Dog_Breed__c
      WHERE External_Id__c = :DogBreedTestSupport.AFFENPINSCHER_ID
      LIMIT 1
    ];
    User viewer = DogBreedTestSupport.createReadOnlyUser();
    DogBreedTypes.ActionResult result;

    System.runAs(viewer) {
      result = DogBreedRepository.deleteBreeds(new List<Id>{ existing.Id });
    }

    Assert.areEqual(0, result.successCount, 'Nothing is deleted without permission');
    Assert.areEqual(1, result.failureCount, 'The record is reported as failed');
    Assert.isTrue(
      result.errors[0]
        .startsWith(String.format(System.Label.DogBreeds_RowFailure, new List<Object>{ 'Affenpinscher', '' })),
      'The message names the breed'
    );
    Assert.areEqual(1, [SELECT COUNT() FROM Dog_Breed__c WHERE Id = :existing.Id], 'The record is still there');
  }

  /**
   * @description Scenario: a batch of 200 rows (the size Salesforce processes in one chunk) is created and then
   * deleted, each in a single call, proving the methods do not run a query or an operation per row.
   */
  @IsTest
  static void createAndDeleteBreedsHandleABatchOf200() {
    List<DogBreedTypes.BreedRow> rows = new List<DogBreedTypes.BreedRow>();
    for (Integer i = 0; i < 200; i++) {
      DogBreedTypes.BreedRow row = new DogBreedTypes.BreedRow();
      row.externalId = 'bulk-' + i;
      row.name = 'Bulk breed ' + i;
      rows.add(row);
    }

    System.runAs(DogBreedTestSupport.manager()) {
      Assert.areEqual(200, DogBreedRepository.createBreeds(rows).successCount, 'All 200 rows are created in one call');

      Map<Id, Dog_Breed__c> created = new Map<Id, Dog_Breed__c>(
        [SELECT Id FROM Dog_Breed__c WHERE External_Id__c LIKE 'bulk-%']
      );
      Assert.areEqual(200, created.size(), 'All 200 records exist');

      Assert.areEqual(
        200,
        DogBreedRepository.deleteBreeds(new List<Id>(created.keySet())).successCount,
        'All 200 records are deleted in one call'
      );
      Assert.areEqual(
        0,
        [SELECT COUNT() FROM Dog_Breed__c WHERE External_Id__c LIKE 'bulk-%'],
        'No record of the batch remains'
      );
    }
  }
}
