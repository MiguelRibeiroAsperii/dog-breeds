// Raises a toast: the message bar that appears at the top of the page and fades away
import { ShowToastEvent } from "lightning/platformShowToastEvent";
// The fallback error text, from Custom Labels
import { LABELS } from "c/dogBreedLabels";

// Shared helpers of the Dog Breeds components. This module has no template: other components import its functions.

// Turns whatever was thrown into text the user can read.
// Errors raised by our Apex carry their message in error.body.message.
export function getErrorMessage(error) {
  return error?.body?.message ?? error?.message ?? LABELS.unexpectedError;
}

// Raises a toast from the given component; the variant is "success", "error", "warning" or "info"
export function showToast(component, variant, title, message) {
  component.dispatchEvent(new ShowToastEvent({ variant, title, message }));
}

// True when the breed name holds every word of the search text, wherever they are and whatever their capitals, so
// "GOLD retr" finds "Golden Retriever". Apex applies the same rule when it searches all the breeds
// (DogBreedPageLoader), so both searches find the same breeds. A missing name never matches; a blank text matches
// every name.
export function matchesSearch(name, searchText) {
  const words = (searchText ?? "").trim().toLowerCase().split(/\s+/).filter(Boolean);
  const lowerName = (name ?? "").toLowerCase();
  return words.every((word) => lowerName.includes(word));
}
