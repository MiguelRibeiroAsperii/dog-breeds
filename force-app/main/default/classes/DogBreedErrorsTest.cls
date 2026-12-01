/**
 * @description Tests for DogBreedErrors.
 */
@SuppressWarnings('PMD.ApexUnitTestClassShouldHaveRunAs')
@IsTest
private class DogBreedErrorsTest {
  /**
   * @description Scenario: an exception built with a message reports that same message, so the component can show
   * the cause to the user instead of a generic text.
   */
  @IsTest
  static void buildKeepsTheMessage() {
    AuraHandledException error = DogBreedErrors.build('Could not reach the Dog API');

    Assert.areEqual('Could not reach the Dog API', error.getMessage(), 'The browser and Apex see the same message');
  }
}
