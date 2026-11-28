/**
 * @description Builds the exceptions that the Dog Breeds classes throw to the browser. It has its own class so the
 * API client, the page loader, the records class and the controller all report errors in the same way.
 */
public with sharing class DogBreedErrors {
  /**
   * @description Creates an exception that carries a readable message, so the component can show the root cause to
   * the user instead of a generic text.
   * @param message The text the browser receives
   * @return The exception, ready to be thrown
   */
  public static AuraHandledException build(String message) {
    // The message passed here is the text the browser receives
    AuraHandledException error = new AuraHandledException(message);

    // Without this, Apex's getMessage() returns a generic text instead of our message,
    // therefore the component cannot show the cause to the user
    error.setMessage(message);
    return error;
  }
}
