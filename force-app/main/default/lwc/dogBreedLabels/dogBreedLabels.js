// Every text the Dog Breeds components show, as Custom Labels (Setup > Custom Labels, category "DogBreeds"), so the
// app can be translated without changing the code. Each label is imported once here and shared under a short name.

import CARD_TITLE from "@salesforce/label/c.DogBreeds_CardTitle";
import LOADING from "@salesforce/label/c.DogBreeds_Loading";
import ERROR from "@salesforce/label/c.DogBreeds_Error";
import TRY_AGAIN from "@salesforce/label/c.DogBreeds_TryAgain";
import COLUMN_BREED_NAME from "@salesforce/label/c.DogBreeds_ColumnBreedName";
import COLUMN_DESCRIPTION from "@salesforce/label/c.DogBreeds_ColumnDescription";
import COLUMN_AVERAGE_LIFESPAN from "@salesforce/label/c.DogBreeds_ColumnAverageLifespan";
import COLUMN_MALE_WEIGHT from "@salesforce/label/c.DogBreeds_ColumnMaleWeight";
import COLUMN_FEMALE_WEIGHT from "@salesforce/label/c.DogBreeds_ColumnFemaleWeight";
import COLUMN_HYPOALLERGENIC from "@salesforce/label/c.DogBreeds_ColumnHypoallergenic";
import COLUMN_ORIGIN from "@salesforce/label/c.DogBreeds_ColumnOrigin";
import COLUMN_IN_ORG from "@salesforce/label/c.DogBreeds_ColumnInOrg";
import ACTION_NAVIGATE from "@salesforce/label/c.DogBreeds_ActionNavigate";
import ACTION_DELETE from "@salesforce/label/c.DogBreeds_ActionDelete";
import ACTION_CREATE from "@salesforce/label/c.DogBreeds_ActionCreate";
import ONE_BREED from "@salesforce/label/c.DogBreeds_OneBreed";
import MANY_BREEDS from "@salesforce/label/c.DogBreeds_ManyBreeds";
import SEARCH_ALL_BREEDS from "@salesforce/label/c.DogBreeds_SearchAllBreeds";
import SEARCH_PLACEHOLDER_PAGE from "@salesforce/label/c.DogBreeds_SearchPlaceholderPage";
import SEARCH_PLACEHOLDER_ALL from "@salesforce/label/c.DogBreeds_SearchPlaceholderAll";
import CREATE_SELECTED from "@salesforce/label/c.DogBreeds_CreateSelected";
import DELETE_SELECTED from "@salesforce/label/c.DogBreeds_DeleteSelected";
import CREATE_SELECTED_HELP from "@salesforce/label/c.DogBreeds_CreateSelectedHelp";
import DELETE_SELECTED_HELP from "@salesforce/label/c.DogBreeds_DeleteSelectedHelp";
import TOTAL_AVAILABLE from "@salesforce/label/c.DogBreeds_TotalAvailable";
import SEARCH_MATCHES_ONE from "@salesforce/label/c.DogBreeds_SearchMatchesOne";
import SEARCH_MATCHES_MANY from "@salesforce/label/c.DogBreeds_SearchMatchesMany";
import PAGE_FILTER_MATCHES from "@salesforce/label/c.DogBreeds_PageFilterMatches";
import EMPTY_PAGE_FILTER from "@salesforce/label/c.DogBreeds_EmptyPageFilter";
import EMPTY_SEARCH from "@salesforce/label/c.DogBreeds_EmptySearch";
import EMPTY_LIST from "@salesforce/label/c.DogBreeds_EmptyList";
import LOAD_FAILED_TITLE from "@salesforce/label/c.DogBreeds_LoadFailedTitle";
import ACTION_FAILED_TITLE from "@salesforce/label/c.DogBreeds_ActionFailedTitle";
import CREATED_TITLE from "@salesforce/label/c.DogBreeds_CreatedTitle";
import DELETED_TITLE from "@salesforce/label/c.DogBreeds_DeletedTitle";
import CREATED_PARTIAL_TITLE from "@salesforce/label/c.DogBreeds_CreatedPartialTitle";
import DELETED_PARTIAL_TITLE from "@salesforce/label/c.DogBreeds_DeletedPartialTitle";
import CREATE_FAILED_TITLE from "@salesforce/label/c.DogBreeds_CreateFailedTitle";
import DELETE_FAILED_TITLE from "@salesforce/label/c.DogBreeds_DeleteFailedTitle";
import CREATED_ONE from "@salesforce/label/c.DogBreeds_CreatedOne";
import DELETED_ONE from "@salesforce/label/c.DogBreeds_DeletedOne";
import CREATED_MANY from "@salesforce/label/c.DogBreeds_CreatedMany";
import DELETED_MANY from "@salesforce/label/c.DogBreeds_DeletedMany";
import NOTHING_CHANGED from "@salesforce/label/c.DogBreeds_NothingChanged";
import MORE_ERRORS from "@salesforce/label/c.DogBreeds_MoreErrors";
import DELETE_CONFIRM_MESSAGE from "@salesforce/label/c.DogBreeds_DeleteConfirmMessage";
import DELETE_CONFIRM_TITLE_ONE from "@salesforce/label/c.DogBreeds_DeleteConfirmTitleOne";
import DELETE_CONFIRM_TITLE_MANY from "@salesforce/label/c.DogBreeds_DeleteConfirmTitleMany";
import PREVIOUS from "@salesforce/label/c.DogBreeds_Previous";
import PREVIOUS_HELP from "@salesforce/label/c.DogBreeds_PreviousHelp";
import NEXT from "@salesforce/label/c.DogBreeds_Next";
import NEXT_HELP from "@salesforce/label/c.DogBreeds_NextHelp";
import PAGE from "@salesforce/label/c.DogBreeds_Page";
import GO_TO_PAGE from "@salesforce/label/c.DogBreeds_GoToPage";
import GO_TO_PAGE_HELP from "@salesforce/label/c.DogBreeds_GoToPageHelp";
import OF_LAST_PAGE from "@salesforce/label/c.DogBreeds_OfLastPage";
import INVALID_PAGE from "@salesforce/label/c.DogBreeds_InvalidPage";
import UNEXPECTED_ERROR from "@salesforce/label/c.DogBreeds_UnexpectedError";

// The labels by short name, for example LABELS.tryAgain. Frozen, so no component can change a text by mistake.
export const LABELS = Object.freeze({
  cardTitle: CARD_TITLE,
  loading: LOADING,
  error: ERROR,
  tryAgain: TRY_AGAIN,
  columnBreedName: COLUMN_BREED_NAME,
  columnDescription: COLUMN_DESCRIPTION,
  columnAverageLifespan: COLUMN_AVERAGE_LIFESPAN,
  columnMaleWeight: COLUMN_MALE_WEIGHT,
  columnFemaleWeight: COLUMN_FEMALE_WEIGHT,
  columnHypoallergenic: COLUMN_HYPOALLERGENIC,
  columnOrigin: COLUMN_ORIGIN,
  columnInOrg: COLUMN_IN_ORG,
  actionNavigate: ACTION_NAVIGATE,
  actionDelete: ACTION_DELETE,
  actionCreate: ACTION_CREATE,
  oneBreed: ONE_BREED,
  manyBreeds: MANY_BREEDS,
  searchAllBreeds: SEARCH_ALL_BREEDS,
  searchPlaceholderPage: SEARCH_PLACEHOLDER_PAGE,
  searchPlaceholderAll: SEARCH_PLACEHOLDER_ALL,
  createSelected: CREATE_SELECTED,
  deleteSelected: DELETE_SELECTED,
  createSelectedHelp: CREATE_SELECTED_HELP,
  deleteSelectedHelp: DELETE_SELECTED_HELP,
  totalAvailable: TOTAL_AVAILABLE,
  searchMatchesOne: SEARCH_MATCHES_ONE,
  searchMatchesMany: SEARCH_MATCHES_MANY,
  pageFilterMatches: PAGE_FILTER_MATCHES,
  emptyPageFilter: EMPTY_PAGE_FILTER,
  emptySearch: EMPTY_SEARCH,
  emptyList: EMPTY_LIST,
  loadFailedTitle: LOAD_FAILED_TITLE,
  actionFailedTitle: ACTION_FAILED_TITLE,
  createdTitle: CREATED_TITLE,
  deletedTitle: DELETED_TITLE,
  createdPartialTitle: CREATED_PARTIAL_TITLE,
  deletedPartialTitle: DELETED_PARTIAL_TITLE,
  createFailedTitle: CREATE_FAILED_TITLE,
  deleteFailedTitle: DELETE_FAILED_TITLE,
  createdOne: CREATED_ONE,
  deletedOne: DELETED_ONE,
  createdMany: CREATED_MANY,
  deletedMany: DELETED_MANY,
  nothingChanged: NOTHING_CHANGED,
  moreErrors: MORE_ERRORS,
  deleteConfirmMessage: DELETE_CONFIRM_MESSAGE,
  deleteConfirmTitleOne: DELETE_CONFIRM_TITLE_ONE,
  deleteConfirmTitleMany: DELETE_CONFIRM_TITLE_MANY,
  previous: PREVIOUS,
  previousHelp: PREVIOUS_HELP,
  next: NEXT,
  nextHelp: NEXT_HELP,
  page: PAGE,
  goToPage: GO_TO_PAGE,
  goToPageHelp: GO_TO_PAGE_HELP,
  ofLastPage: OF_LAST_PAGE,
  invalidPage: INVALID_PAGE,
  unexpectedError: UNEXPECTED_ERROR
});

// Puts values into the numbered placeholders of a label: formatLabel("{0} of {1}", 2, 10) gives "2 of 10". A placeholder
// without a value is left as it is, so a missing value shows up instead of disappearing.
export function formatLabel(label, ...values) {
  return label.replace(/\{(\d+)\}/g, (placeholder, index) => {
    const position = Number(index);
    return position < values.length ? String(values[position]) : placeholder;
  });
}
