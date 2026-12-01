import { ShowToastEvent } from "lightning/platformShowToastEvent";
import { LABELS } from "c/dogBreedLabels";

// Errors raised by our Apex carry their message in error.body.message
export function getErrorMessage(error) {
  return error?.body?.message ?? error?.message ?? LABELS.unexpectedError;
}

export function showToast(component, variant, title, message) {
  component.dispatchEvent(new ShowToastEvent({ variant, title, message }));
}

// "GOLD retr" finds "Golden Retriever". Apex applies the same rule when it searches all the breeds
// (DogBreedPageLoader), so both searches find the same breeds.
export function matchesSearch(name, searchText) {
  const words = (searchText ?? "").trim().toLowerCase().split(/\s+/).filter(Boolean);
  const lowerName = (name ?? "").toLowerCase();
  return words.every((word) => lowerName.includes(word));
}
