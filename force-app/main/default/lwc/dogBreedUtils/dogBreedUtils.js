// Raises a toast: the message bar that appears at the top of the page and fades away
import { ShowToastEvent } from "lightning/platformShowToastEvent";

// Shared helpers of the Dog Breeds components. This module has no template: other components import its functions.

// Turns whatever was thrown into text the user can read.
// Errors raised by our Apex carry their message in error.body.message.
export function getErrorMessage(error) {
  return error?.body?.message ?? error?.message ?? "Unexpected error.";
}

// Raises a toast from the given component; the variant is "success", "error", "warning" or "info"
export function showToast(component, variant, title, message) {
  component.dispatchEvent(new ShowToastEvent({ variant, title, message }));
}
