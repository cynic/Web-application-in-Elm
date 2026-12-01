module AgentReleaseForm exposing (Model, Msg, init, update, view)

import File exposing (File)
import Html exposing (Html, div)
import Html.Attributes exposing (class)
import Html.Events exposing (onSubmit)
import Http
import Json.Encode as E
import SurveyFormComponents as C
import SurveyFormHttp as FormHttp
import SurveyFormOptions as Options exposing (AgentOption, FormOptions, ImplementerOption, RearingEntityOption, SiteOption)


type alias Model =
    { siteId : String
    , dateReleased : String
    , releaseYear : String
    , agentId : String
    , numberReleased : String
    , contactName : String
    , implementerId : String
    , newImplementer : String
    , rearingEntityId : String
    , newRearingEntity : String
    , notes : String
    , photos : List File
    , photoInputKey : Int
    , saving : Bool
    , error : Maybe String
    , success : Maybe String
    }


type Msg
    = SiteChanged String
    | DateChanged String
    | YearChanged String
    | AgentChanged String
    | NumberChanged String
    | ContactChanged String
    | ImplementerChanged String
    | NewImplementerChanged String
    | RearingEntityChanged String
    | NewRearingEntityChanged String
    | NotesChanged String
    | PhotosSelected (List File)
    | RemovePhoto Int
    | Save
    | Response (Result String Int)


init : FormOptions -> String -> String -> Model
init _ _ _ =
    { siteId = ""
    , dateReleased = ""
    , releaseYear = ""
    , agentId = ""
    , numberReleased = ""
    , contactName = ""
    , implementerId = ""
    , newImplementer = ""
    , rearingEntityId = ""
    , newRearingEntity = ""
    , notes = ""
    , photos = []
    , photoInputKey = 0
    , saving = False
    , error = Nothing
    , success = Nothing
    }


update : String -> String -> FormOptions -> Msg -> Model -> ( Model, Cmd Msg )
update baseUrl csrfToken options msg model =
    case msg of
        SiteChanged value ->
            ( { model | siteId = value, error = Nothing }, Cmd.none )

        DateChanged value ->
            ( { model | dateReleased = value, error = Nothing }, Cmd.none )

        YearChanged value ->
            ( { model | releaseYear = value, error = Nothing }, Cmd.none )

        AgentChanged value ->
            ( { model | agentId = value, error = Nothing }, Cmd.none )

        NumberChanged value ->
            ( { model | numberReleased = value }, Cmd.none )

        ContactChanged value ->
            ( { model | contactName = value }, Cmd.none )

        ImplementerChanged value ->
            ( { model | implementerId = value }, Cmd.none )

        NewImplementerChanged value ->
            ( { model | newImplementer = value }, Cmd.none )

        RearingEntityChanged value ->
            ( { model | rearingEntityId = value }, Cmd.none )

        NewRearingEntityChanged value ->
            ( { model | newRearingEntity = value }, Cmd.none )

        NotesChanged value ->
            ( { model | notes = value }, Cmd.none )

        PhotosSelected files ->
            ( { model | photos = model.photos ++ files }, Cmd.none )

        RemovePhoto index ->
            ( { model | photos = removeAt index model.photos }, Cmd.none )

        Save ->
            save baseUrl csrfToken options model

        Response result ->
            case result of
                Ok _ ->
                    ( { model
                        | siteId = ""
                        , dateReleased = ""
                        , releaseYear = ""
                        , agentId = ""
                        , numberReleased = ""
                        , contactName = ""
                        , implementerId = ""
                        , newImplementer = ""
                        , rearingEntityId = ""
                        , newRearingEntity = ""
                        , notes = ""
                        , photos = []
                        , photoInputKey = model.photoInputKey + 1
                        , saving = False
                        , error = Nothing
                        , success = Just "Agent release saved."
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


save : String -> String -> FormOptions -> Model -> ( Model, Cmd Msg )
save baseUrl csrfToken options model =
    if model.saving then
        ( model, Cmd.none )

    else if String.isEmpty model.siteId || String.isEmpty model.agentId then
        ( { model | error = Just "Site and agent are required.", success = Nothing }, Cmd.none )

    else if String.isEmpty model.releaseYear && String.isEmpty model.dateReleased then
        ( { model | error = Just "Enter a release year or date.", success = Nothing }, Cmd.none )

    else
        ( { model | saving = True, error = Nothing, success = Nothing }
        , Http.request
            { method = "POST"
            , url = baseUrl ++ "/uploading/agent-release"
            , body = multipartBody model
            , headers = [ Http.header "x-csrf-token" csrfToken ]
            , expect = Http.expectStringResponse Response FormHttp.decodeApiResponse
            , timeout = Nothing
            , tracker = Nothing
            }
        )


multipartBody : Model -> Http.Body
multipartBody model =
    let
        payload =
            E.object
                [ ( "siteId", E.string model.siteId )
                , ( "dateReleased", E.string model.dateReleased )
                , ( "releaseYear", E.string model.releaseYear )
                , ( "agentId", E.string model.agentId )
                , ( "numberReleased", E.string model.numberReleased )
                , ( "contactName", E.string model.contactName )
                , ( "implementerId", E.string model.implementerId )
                , ( "newImplementer", E.string model.newImplementer )
                , ( "rearingEntityId", E.string model.rearingEntityId )
                , ( "newRearingEntity", E.string model.newRearingEntity )
                , ( "notes", E.string model.notes )
                ]

        textParts =
            [ Http.stringPart "payload" (E.encode 0 payload) ]

        fileParts =
            List.indexedMap
                (\index file -> Http.filePart ("photos[" ++ String.fromInt index ++ "]") file)
                model.photos
    in
    Http.multipartBody (textParts ++ fileParts)


removeAt : Int -> List a -> List a
removeAt index items =
    items
        |> List.indexedMap Tuple.pair
        |> List.filter (\( rowIndex, _ ) -> rowIndex /= index)
        |> List.map Tuple.second


view : Model -> FormOptions -> Html Msg
view model options =
    let
        siteOptions =
            List.map (\site -> ( String.fromInt site.id, siteLabel site )) options.sites

        agentOptions =
            List.map (\agent -> ( String.fromInt agent.id, agentLabel agent )) options.agents

        implementerOptions =
            ( "", "None" )
                :: List.map
                    (\implementer -> ( String.fromInt implementer.id, implementerLabel implementer ))
                    options.implementers

        rearingOptions =
            ( "", "None" )
                :: List.map
                    (\entity -> ( String.fromInt entity.id, entity.name ))
                    options.rearingEntities
    in
    div []
        [ C.banner "error" model.error
        , C.banner "success" model.success
        , Html.form [ onSubmit Save ]
            [ div [ class "survey-header-grid" ]
                [ C.selectField "Site" True siteOptions model.siteId SiteChanged
                , C.selectField "Agent" True agentOptions model.agentId AgentChanged
                , C.dateField "Release date" False model.dateReleased DateChanged
                , C.numberField "Release year" False model.releaseYear "e.g. 2026" YearChanged
                , C.numberField "Number released" False model.numberReleased "Number" NumberChanged
                ]
            , C.textField "Contact" False model.contactName "Contact person" ContactChanged
            , div [ class "survey-header-grid" ]
                [ C.selectField "Implementer" False implementerOptions model.implementerId ImplementerChanged
                , C.textField "New implementer" False model.newImplementer "Only if missing" NewImplementerChanged
                ]
            , div [ class "survey-header-grid" ]
                [ C.selectField "Mass-rearing institute" False rearingOptions model.rearingEntityId RearingEntityChanged
                , C.textField "New rearing institute" False model.newRearingEntity "Only if missing" NewRearingEntityChanged
                ]
            , C.textareaField "Release notes" False model.notes NotesChanged
            , C.fileInput "Photos" model.photoInputKey PhotosSelected
            , C.photoList model.photos RemovePhoto
            , div [ class "uploading-buttons" ]
                [ C.submitButton model.saving "Save agent release" "Saving…" ]
            ]
        ]


siteLabel : SiteOption -> String
siteLabel site =
    case site.location of
        Just location ->
            site.name ++ " — " ++ location

        Nothing ->
            site.name


agentLabel : AgentOption -> String
agentLabel agent =
    case agent.code of
        Just code ->
            code ++ " — " ++ agent.name

        Nothing ->
            agent.name


implementerLabel : ImplementerOption -> String
implementerLabel implementer =
    case implementer.name of
        Just name ->
            name

        Nothing ->
            Maybe.withDefault "Unnamed implementer" implementer.organisation
