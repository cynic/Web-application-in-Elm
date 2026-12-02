module Places exposing (main)

import Browser
import Html exposing (..)
import Html.Attributes exposing (..)
import Html.Events exposing (onClick, onInput)
import Http
import Json.Decode as Decode
import Json.Decode.Pipeline as Pipeline
import Url


-- MODEL


type alias Flags =
    { baseUrl : String
    , csrfToken : String
    , collection : String
    }


type alias Place =
    { id : String
    , name : String
    , legacyId : String
    , location : String
    , province : String
    , country : String
    , latitude : String
    , longitude : String
    , waterBody : String
    , riverSystem : String
    , resolutionStatus : String
    }


type alias Model =
    { collection : String
    , documents : List Place
    , searchText : String
    , activeSearch : String
    , currentPage : Int
    , itemsPerPage : Int
    , baseUrl : String
    , error : Maybe String
    , isLoading : Bool
    }


type Msg
    = FetchDocuments
    | GotDocuments (Result Http.Error Response)
    | SearchTextChanged String
    | ClearSearch
    | NextPage
    | PrevPage



-- INIT


init : Flags -> ( Model, Cmd Msg )
init flags =
    ( { collection = flags.collection
      , documents = []
      , searchText = ""
      , activeSearch = ""
      , currentPage = 1
      , itemsPerPage = 12
      , baseUrl = flags.baseUrl
      , error = Nothing
      , isLoading = True
      }
    , fetchDocuments flags.baseUrl flags.collection
    )



-- UPDATE


update : Msg -> Model -> ( Model, Cmd Msg )
update msg model =
    case msg of
        FetchDocuments ->
            let
                search =
                    String.trim model.searchText
            in
            ( { model
                | searchText = search
                , activeSearch = search
                , currentPage = 1
                , error = Nothing
              }
            , Cmd.none
            )

        GotDocuments (Ok response) ->
            ( { model
                | documents = response.documents
                , error = Nothing
                , isLoading = False
              }
            , Cmd.none
            )

        GotDocuments (Err err) ->
            ( { model
                | error = Just (httpErrorToString err)
                , isLoading = False
              }
            , Cmd.none
            )

        SearchTextChanged searchText ->
            ( { model | searchText = searchText }, Cmd.none )

        ClearSearch ->
            ( { model
                | searchText = ""
                , activeSearch = ""
                , currentPage = 1
              }
            , Cmd.none
            )

        NextPage ->
            ( { model
                | currentPage =
                    Basics.min
                        (model.currentPage + 1)
                        (totalPages model)
              }
            , Cmd.none
            )

        PrevPage ->
            ( { model
                | currentPage = Basics.max 1 (model.currentPage - 1)
              }
            , Cmd.none
            )



-- VIEW


view : Model -> Html Msg
view model =
    let
        start =
            (model.currentPage - 1) * model.itemsPerPage

        visibleDocuments =
            filteredDocuments model
                |> List.drop start
                |> List.take model.itemsPerPage
    in
    div [ class "collection-page site-content-width animate-fade-in" ]
        [ div [ class "collection-header" ]
            [ div []
                [ h1 [ class "collection-title" ] [ text (collectionTitle model) ]
                , p [ class "collection-description" ] [ text (collectionDescription model) ]
                ]
            , if model.collection == "Sites" then
                a
                    [ href "/uploading?form=site-admin"
                    , class "collection-import-button"
                    ]
                    [ text "Add a site" ]

              else
                text ""
            ]

        , div [ class "collection-search-bar" ]
            [ input
                [ class "collection-search-input"
                , type_ "text"
                , placeholder (collectionSearchPlaceholder model)
                , value model.searchText
                , onInput SearchTextChanged
                ]
                []
            , div [ class "collection-search-actions" ]
                [ button
                    [ class "collection-search-button"
                    , onClick FetchDocuments
                    ]
                    [ text "Search" ]
                , button
                    [ class "collection-clear-button"
                    , onClick ClearSearch
                    ]
                    [ text "Clear" ]
                ]
            ]

        , case model.error of
            Just errorMsg ->
                div [ class "collection-error" ] [ text errorMsg ]

            Nothing ->
                text ""

        , if model.isLoading then
            div [ class "collection-loading" ]
                [ text ("Loading " ++ String.toLower (collectionTitle model) ++ "...") ]

          else
            div [ class "collection-grid-panel" ]
                [ if List.isEmpty visibleDocuments then
                    div [ class "collection-empty" ]
                        [ text ("No " ++ String.toLower (collectionTitle model) ++ " found.") ]

                  else
                    div [ class "collection-grid" ]
                        (List.map (documentCard model) visibleDocuments)

                , div [ class "collection-pagination" ]
                    [ button
                        [ onClick PrevPage
                        , disabled (model.currentPage == 1)
                        , class "collection-pagination-button"
                        ]
                        [ text "Previous" ]

                    , span [ class "collection-page-number" ]
                        [ text
                            ("Page "
                                ++ String.fromInt model.currentPage
                                ++ " of "
                                ++ String.fromInt (totalPages model)
                            )
                        ]

                    , button
                        [ onClick NextPage
                        , disabled (model.currentPage >= totalPages model)
                        , class "collection-pagination-button"
                        ]
                        [ text "Next" ]
                    ]
                ]
        ]


documentCard : Model -> Place -> Html Msg
documentCard model place =
    div [ class "collection-card" ]
        [ div [ class "collection-card-heading" ]
            [ h2 [ class "collection-card-title" ]
                [ text
                    (if String.isEmpty place.name then
                        "Unnamed " ++ singularLabel model

                     else
                        place.name
                    )
                ]
            ]

        , div [ class "collection-card-details" ]
            [ viewField (legacyIdLabel model) place.legacyId
            , viewField "Location" place.location
            , viewField "Province" place.province
            , viewField "Country" place.country
            , viewField "Water body" place.waterBody
            , viewField "River system" place.riverSystem
            , viewField "Coordinates" (coordinates place)
            , viewField "Resolution" place.resolutionStatus
            ]

        , div [ class "collection-card-actions" ]
            [ a
                [ href
                    ("/documents/"
                        ++ place.id
                        ++ "?collection="
                        ++ model.collection
                        ++ "&return="
                        ++ Url.percentEncode (collectionPath model)
                    )
                , class "collection-view-button"
                ]
                [ text "View Record" ]
            ]
        ]


viewField : String -> String -> Html msg
viewField label value =
    if String.isEmpty value then
        text ""

    else
        p []
            [ span [ class "collection-field-label" ] [ text label ]
            , text value
            ]


coordinates : Place -> String
coordinates place =
    if String.isEmpty place.latitude && String.isEmpty place.longitude then
        ""

    else if String.isEmpty place.latitude then
        place.longitude

    else if String.isEmpty place.longitude then
        place.latitude

    else
        place.latitude ++ ", " ++ place.longitude


collectionTitle : Model -> String
collectionTitle model =
    if model.collection == "Locations" then
        "Locations Collection"

    else
        "Sites Collection"


collectionDescription : Model -> String
collectionDescription model =
    if model.collection == "Locations" then
        "Browse the locality records that underpin survey sites and historical geography."

    else
        "Browse survey sites, their coordinates, and local water bodies."


collectionSearchPlaceholder : Model -> String
collectionSearchPlaceholder model =
    "Search " ++ String.toLower (collectionTitle model) ++ "..."


collectionPath : Model -> String
collectionPath model =
    if model.collection == "Locations" then
        "/records/locations"

    else
        "/records/sites"


singularLabel : Model -> String
singularLabel model =
    if model.collection == "Locations" then
        "location"

    else
        "site"


legacyIdLabel : Model -> String
legacyIdLabel model =
    if model.collection == "Locations" then
        "Location ID"

    else
        "Site ID"


filteredDocuments : Model -> List Place
filteredDocuments model =
    let
        search =
            String.toLower model.activeSearch
    in
    if String.isEmpty search then
        model.documents

    else
        List.filter
            (\place ->
                List.any (String.contains search)
                    [ String.toLower place.name
                    , String.toLower place.legacyId
                    , String.toLower place.location
                    , String.toLower place.province
                    , String.toLower place.country
                    ]
            )
            model.documents


totalPages : Model -> Int
totalPages model =
    Basics.max 1
        ((List.length (filteredDocuments model) + model.itemsPerPage - 1)
            // model.itemsPerPage
        )



-- HTTP


fetchDocuments : String -> String -> Cmd Msg
fetchDocuments baseUrl collection =
    Http.get
        { url = baseUrl ++ "/api/Mongodb/document?collection=" ++ collection
        , expect = Http.expectJson GotDocuments responseDecoder
        }


type alias Response =
    { documents : List Place }


responseDecoder : Decode.Decoder Response
responseDecoder =
    Decode.succeed Response
        |> Pipeline.required "documents" (Decode.list documentDecoder)


stringOrNumber : Decode.Decoder String
stringOrNumber =
    Decode.oneOf
        [ Decode.string
        , Decode.int |> Decode.map String.fromInt
        , Decode.float |> Decode.map String.fromFloat
        , Decode.null ""
        ]


nameDecoder : Decode.Decoder String
nameDecoder =
    Decode.oneOf
        [ Decode.field "siteName" stringOrNumber
        , Decode.field "sitename" stringOrNumber
        , Decode.field "name" stringOrNumber
        , Decode.field "location" stringOrNumber
        , Decode.succeed ""
        ]


legacyIdDecoder : Decode.Decoder String
legacyIdDecoder =
    Decode.oneOf
        [ Decode.field "siteId" stringOrNumber
        , Decode.field "locationId" stringOrNumber
        , Decode.succeed ""
        ]


documentDecoder : Decode.Decoder Place
documentDecoder =
    Decode.succeed Place
        |> Pipeline.required "_id" Decode.string
        |> Pipeline.required "name" nameDecoder
        |> Pipeline.required "legacyId" legacyIdDecoder
        |> Pipeline.optional "location" stringOrNumber ""
        |> Pipeline.optional "province" stringOrNumber ""
        |> Pipeline.optional "country" stringOrNumber ""
        |> Pipeline.optional "latitude" stringOrNumber ""
        |> Pipeline.optional "longitude" stringOrNumber ""
        |> Pipeline.optional "waterBody" stringOrNumber ""
        |> Pipeline.optional "riverSystem" stringOrNumber ""
        |> Pipeline.optional "resolutionStatus" stringOrNumber ""


httpErrorToString : Http.Error -> String
httpErrorToString err =
    case err of
        Http.BadUrl url ->
            "Bad URL: " ++ url

        Http.Timeout ->
            "Request timed out"

        Http.NetworkError ->
            "Network error"

        Http.BadStatus status ->
            "Bad response: " ++ String.fromInt status

        Http.BadBody body ->
            "Decoding error: " ++ body



-- SUBSCRIPTIONS


subscriptions : Model -> Sub Msg
subscriptions _ =
    Sub.none



-- MAIN


main : Program Flags Model Msg
main =
    Browser.element
        { init = init
        , update = update
        , subscriptions = subscriptions
        , view = view
        }
