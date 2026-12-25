/**
 * Pintu masuk untuk memasang EMPAT fungsi kedai Supabase sahaja, sebagai
 * codebase Firebase yang berasingan ("own-shops"). Pemasangan ini tidak boleh
 * mengubah atau memadam fungsi lain, dan tidak meminta rahsia fungsi lain.
 * Lihat `scripts/pasang_kedai_supabase.sh`.
 */
import {setGlobalOptions} from "firebase-functions/v2";

import {REGION} from "./config/constants";

setGlobalOptions({region: REGION, maxInstances: 10});

export {getSuggestionsOwn} from "./callable/getSuggestions";
export {nextSuggestionOwn} from "./callable/nextSuggestion";
export {getNearbyPlacesOwn} from "./callable/getNearbyPlacesOwn";
export {searchCheckinPlacesOwn} from "./callable/searchCheckinPlaces";
