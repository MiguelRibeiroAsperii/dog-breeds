/**
 * @description Reads and changes the Dog Breed records of the org: finds which breeds from the Dog API already exist,
 * creates records from table rows and deletes records. Everything runs in user mode, so the running user's
 * object, field and sharing permissions always apply. Errors are logged at ERROR level so support can see the
 * technical cause behind the friendly message the user gets.
 */
public with sharing class DogBreedRepository {
  // The lengths of the text fields, read from the object itself, so a field that gets longer or shorter never needs
  // a change here
  private static final Integer NAME_LENGTH = Dog_Breed__c.Name.getDescribe().getLength();
  private static final Integer DESCRIPTION_LENGTH = Dog_Breed__c.Description__c.getDescribe().getLength();
  private static final Integer ORIGIN_LENGTH = Dog_Breed__c.Origin__c.getDescribe().getLength();

  /**
   * @description Finds which of the given Dog API ids already exist as Dog Breed records.
   * @param externalIds The Dog API ids to look up.
   * @return A map from Dog API id to Salesforce record id, holding only the ids that exist.
   */
  @SuppressWarnings('PMD.AvoidDebugStatements')
  public static Map<String, Id> findExisting(Set<String> externalIds) {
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
      throw DogBreedErrors.build(System.Label.DogBreeds_NoReadPermission);
    }
    return recordIdsByExternalId;
  }

  /**
   * @description Fills recordId on every row of the page whose breed already exists in the org; the other rows keep
   * an empty recordId.
   * @param page The page whose rows are checked.
   */
  public static void markExistingBreeds(DogBreedController.BreedPage page) {
    // Collect the API ids of the breeds on this page
    Set<String> externalIds = new Set<String>();
    for (DogBreedController.BreedRow row : page.breeds) {
      externalIds.add(row.externalId);
    }

    // One query finds which of them already exist in the org
    Map<String, Id> recordIds = findExisting(externalIds);

    // A row gets its record id when it exists, and stays empty when it does not
    for (DogBreedController.BreedRow row : page.breeds) {
      row.recordId = recordIds.get(row.externalId);
    }
  }

  /**
   * @description Creates Dog Breed records from table rows. A row that fails does not stop the others.
   * @param breeds The rows to create.
   * @return How many rows were created, how many failed, and the reason for each failure.
   */
  public static DogBreedController.ActionResult createBreeds(List<DogBreedController.BreedRow> breeds) {
    DogBreedController.ActionResult result = new DogBreedController.ActionResult();

    // Nothing to create
    if (breeds == null || breeds.isEmpty()) {
      return result;
    }

    // Build one record per valid row; text longer than its field is shortened (with "...") instead of failing the row.
    // sentRows holds the rows that are really inserted, in the same order as records, to match each result to its row
    List<Dog_Breed__c> records = new List<Dog_Breed__c>();
    List<DogBreedController.BreedRow> sentRows = new List<DogBreedController.BreedRow>();
    for (DogBreedController.BreedRow row : breeds) {
      // The object does not make the name mandatory, so Salesforce would save a nameless record: reject it here
      if (String.isBlank(row.name)) {
        result.failureCount++;
        result.errors.add(describeFailure(row.name, System.Label.DogBreeds_NameRequired));
        continue;
      }
      sentRows.add(row);
      records.add(toRecord(row));
    }

    // allOrNone is false so one bad row does not stop the others; USER_MODE applies the user's permissions
    List<Database.SaveResult> saveResults = Database.insert(records, false, AccessLevel.USER_MODE);

    // The results come back in the same order as the records, so the index tells us which sent row each result
    // belongs to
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
   * A record that fails does not stop the others.
   * @param recordIds The ids of the records to delete.
   * @return How many records were deleted, how many failed, and the reason for each failure.
   */
  @SuppressWarnings('PMD.AvoidDebugStatements')
  public static DogBreedController.ActionResult deleteBreeds(List<Id> recordIds) {
    DogBreedController.ActionResult result = new DogBreedController.ActionResult();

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
      throw DogBreedErrors.build(System.Label.DogBreeds_NoDeletePermission);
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

  // Builds the record for one table row; text longer than its field is shortened instead of failing the row
  private static Dog_Breed__c toRecord(DogBreedController.BreedRow row) {
    return new Dog_Breed__c(
      Name = row.name?.abbreviate(NAME_LENGTH),
      External_Id__c = row.externalId,
      Description__c = row.description?.abbreviate(DESCRIPTION_LENGTH),
      Average_Lifespan__c = row.averageLifespan,
      Male_Average_Weight__c = row.maleAverageWeight,
      Female_Average_Weight__c = row.femaleAverageWeight,
      Hypoallergenic__c = row.hypoallergenic == true,
      Origin__c = row.originCountry?.abbreviate(ORIGIN_LENGTH)
    );
  }

  // Builds the message shown for one row the database refused: the breed name followed by the reason
  private static String describeFailure(String breedName, Database.Error error) {
    // A duplicate external id means the breed already exists, which deserves a plain sentence
    String reason = error.getStatusCode() == StatusCode.DUPLICATE_VALUE
      ? System.Label.DogBreeds_AlreadyExists
      : error.getMessage();
    return describeFailure(breedName, reason);
  }

  // Builds the message shown for one failed row: the breed name followed by the reason
  private static String describeFailure(String breedName, String reason) {
    // A breed without a name still needs something to point at
    String label = String.isBlank(breedName) ? System.Label.DogBreeds_NamelessBreed : breedName;
    // "Name: reason" is a label too, so a translation can change the punctuation or the order
    return String.format(System.Label.DogBreeds_RowFailure, new List<Object>{ label, reason });
  }
}
