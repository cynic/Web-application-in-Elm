module SiteForm exposing (Model, Msg, init, update, view)

import Html exposing (Html, div, label, option, select, span, text)
import Html.Attributes exposing (class, selected, value)
import Html.Events exposing (onInput, onSubmit)
import Http
import Json.Encode as E
import SurveyFormComponents as C
import SurveyFormHttp as FormHttp
import SurveyFormOptions as Options exposing (FormOptions, SiteOption)


type alias Model =
    { editingId : String
    , siteName : String
    , locationName : String
    , latitude : String
    , longitude : String
    , waterBody : String
    , riverSystem : String
    , province : String
    , countryId : String
    , regionId : String
    , municipalityId : String
    , qdgc : String
    , contactText : String
    , comments : String
    , saving : Bool
    , error : Maybe String
    , success : Maybe String
    }


type Msg
    = EditingSiteChanged String
    | SiteNameChanged String
    | LocationNameChanged String
    | LatitudeChanged String
    | LongitudeChanged String
    | WaterBodyChanged String
    | RiverSystemChanged String
    | ProvinceChanged String
    | CountryIdChanged String
    | RegionIdChanged String
    | MunicipalityIdChanged String
    | QdgcChanged String
    | ContactTextChanged String
    | CommentsChanged String
    | Save
    | Response (Result String Int)


init : FormOptions -> String -> String -> Model
init _ _ _ =
    empty


empty : Model
empty =
    { editingId = ""
    , siteName = ""
    , locationName = ""
    , latitude = ""
    , longitude = ""
    , waterBody = ""
    , riverSystem = ""
    , province = ""
    , countryId = ""
    , regionId = ""
    , municipalityId = ""
    , qdgc = ""
    , contactText = ""
    , comments = ""
    , saving = False
    , error = Nothing
    , success = Nothing
    }


update : String -> String -> FormOptions -> Msg -> Model -> ( Model, Cmd Msg )
update baseUrl csrfToken options msg model =
    case msg of
        EditingSiteChanged value ->
            if value == "" then
                ( { empty | success = model.success }, Cmd.none )

            else
                let
                    site =
                        fromSite (findSite options value)
                in
                ( { site | success = model.success }, Cmd.none )

        SiteNameChanged value ->
            ( { model | siteName = value, error = Nothing }, Cmd.none )

        LocationNameChanged value ->
            ( { model | locationName = value }, Cmd.none )

        LatitudeChanged value ->
            ( { model | latitude = value }, Cmd.none )

        LongitudeChanged value ->
            ( { model | longitude = value }, Cmd.none )

        WaterBodyChanged value ->
            ( { model | waterBody = value }, Cmd.none )

        RiverSystemChanged value ->
            ( { model | riverSystem = value }, Cmd.none )

        ProvinceChanged value ->
            ( { model | province = value }, Cmd.none )

        CountryIdChanged value ->
            ( { model | countryId = value }, Cmd.none )

        RegionIdChanged value ->
            ( { model | regionId = value }, Cmd.none )

        MunicipalityIdChanged value ->
            ( { model | municipalityId = value }, Cmd.none )

        QdgcChanged value ->
            ( { model | qdgc = value }, Cmd.none )

        ContactTextChanged value ->
            ( { model | contactText = value }, Cmd.none )

        CommentsChanged value ->
            ( { model | comments = value }, Cmd.none )

        Save ->
            save baseUrl csrfToken model

        Response result ->
            case result of
                Ok _ ->
                    ( { model
                        | saving = False
                        , error = Nothing
                        , success = Just "Site saved."
                      }
                    , Cmd.none
                    )

                Err message ->
                    ( { model
                        | saving = False
                        , error = Just message
                        , success = Nothing
                      }
                    , Cmd.none
                    )


save : String -> String -> Model -> ( Model, Cmd Msg )
save baseUrl csrfToken model =
    if model.saving then
        ( model, Cmd.none )

    else if String.isEmpty (String.trim model.siteName) then
        ( { model | error = Just "Site name is required.", success = Nothing }, Cmd.none )

    else
        ( { model | saving = True, error = Nothing, success = Nothing }
        , Http.request
            { method = "POST"
            , url = baseUrl ++ "/uploading/sites"
            , body = Http.jsonBody (payload model)
            , headers = [ Http.header "x-csrf-token" csrfToken ]
            , expect = Http.expectStringResponse Response FormHttp.decodeApiResponse
            , timeout = Nothing
            , tracker = Nothing
            }
        )


payload : Model -> E.Value
payload model =
    E.object
        [ ( "siteId", E.string model.editingId )
        , ( "siteName", E.string model.siteName )
        , ( "locationName", E.string model.locationName )
        , ( "latitude", E.string model.latitude )
        , ( "longitude", E.string model.longitude )
        , ( "waterBody", E.string model.waterBody )
        , ( "riverSystem", E.string model.riverSystem )
        , ( "province", E.string model.province )
        , ( "countryId", E.string model.countryId )
        , ( "regionId", E.string model.regionId )
        , ( "municipalityId", E.string model.municipalityId )
        , ( "qdgc", E.string model.qdgc )
        , ( "contactText", E.string model.contactText )
        , ( "comments", E.string model.comments )
        ]


findSite : FormOptions -> String -> Maybe SiteOption
findSite options value =
    case String.toInt value of
        Just id ->
            List.filter (\site -> site.id == id) options.sites
                |> List.head

        Nothing ->
            Nothing


fromSite : Maybe SiteOption -> Model
fromSite maybeSite =
    case maybeSite of
        Nothing ->
            empty

        Just site ->
            { empty
                | editingId = String.fromInt site.id
                , siteName = site.name
                , locationName = maybeString site.locationName
                , latitude = maybeFloat site.latitude
                , longitude = maybeFloat site.longitude
                , waterBody = maybeString site.waterBody
                , riverSystem = maybeString site.riverSystem
                , province = maybeString site.province
                , countryId = maybeString site.countryId
                , regionId = maybeString site.regionId
                , municipalityId = maybeString site.municipalityId
                , qdgc = maybeString site.qdgc
                , contactText = maybeString site.contactText
                , comments = maybeString site.comments
            }


maybeString : Maybe String -> String
maybeString value =
    Maybe.withDefault "" value


maybeFloat : Maybe Float -> String
maybeFloat value =
    case value of
        Just number ->
            String.fromFloat number

        Nothing ->
            ""


view : Model -> FormOptions -> Html Msg
view model options =
    let
        siteOptions =
            ( "", "New site" )
                :: List.map (\site -> ( String.fromInt site.id, site.name )) options.sites
    in
    div []
        [ C.banner "error" model.error
        , C.banner "success" model.success
        , Html.form [ onSubmit Save ]
            [ C.selectField "Site" False siteOptions model.editingId EditingSiteChanged
            , C.textField "Site name" True model.siteName "Site name" SiteNameChanged
            , C.textField "Locality" False model.locationName "Locality or location name" LocationNameChanged
            , div [ class "survey-header-grid" ]
                [ C.numberField "Latitude" False model.latitude "-29.0" LatitudeChanged
                , C.numberField "Longitude" False model.longitude "30.0" LongitudeChanged
                ]
            , div [ class "survey-header-grid" ]
                [ C.textField "Water body" False model.waterBody "Dam, river, pan…" WaterBodyChanged
                , C.textField "River system" False model.riverSystem "River system" RiverSystemChanged
                ]
            , div [ class "survey-header-grid" ]
                [ C.textField "Province" False model.province "Province" ProvinceChanged
                , C.textField "QDGC" False model.qdgc "QDGC" QdgcChanged
                ]
            , div [ class "survey-header-grid" ]
                [ C.textField "Country code" False model.countryId "e.g. ZA" CountryIdChanged
                , C.textField "Region code" False model.regionId "e.g. ZA-KZN" RegionIdChanged
                ]
            , C.textField "Municipality code" False model.municipalityId "Municipality code" MunicipalityIdChanged
            , C.textField "Contact" False model.contactText "Contact person or notes" ContactTextChanged
            , C.textareaField "Comments" False model.comments CommentsChanged
            , div [ class "survey-internal-note" ]
                [ text "Administrative hierarchy is maintained internally; it is not a separate form." ]
            , div [ class "uploading-buttons" ]
                [ C.submitButton model.saving "Save site" "Saving…" ]
            ]
        ]
