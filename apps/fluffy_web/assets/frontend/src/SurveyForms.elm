module SurveyForms exposing (main)

import AgentReleaseForm
import Browser
import File exposing (File)
import Html exposing (Html, div, h2, input, p, section, span, text)
import Html.Attributes exposing (class, type_, value)
import Html.Events exposing (onInput, onSubmit)
import Http
import Json.Decode as D
import Json.Encode as E
import SiteForm
import SurveyFormComponents as C
import SurveyFormHttp as FormHttp
import SurveyFormOptions as Options exposing (AgentOption, FormOptions, SiteOption, WeedOption)
import WaterHyacinthForm


type Form
    = SiteInspection
    | SurveyWeedsAgents
    | WaterHyacinth
    | AgentRelease
    | SiteAdmin


type alias Flags =
    { csrfToken : String
    , baseUrl : String
    , formOptions : FormOptions
    , form : String
    }


type alias WeedStatus =
    { weedId : Int
    , name : String
    , status : String
    }


type alias SiteInspectionModel =
    { siteId : String
    , inspectedOn : String
    , comments : String
    , statuses : List WeedStatus
    , photos : List File
    , photoInputKey : Int
    , saving : Bool
    , error : Maybe String
    , success : Maybe String
    }


type alias SurveyRow =
    { weedId : String
    , coverage : String
    , agentId : String
    , notes : String
    }


type alias SurveyModel =
    { siteId : String
    , surveyedOn : String
    , surveyType : String
    , dataCapturer : String
    , weather : String
    , notes : String
    , rows : List SurveyRow
    , surveyAgentIds : List Int
    , photos : List File
    , photoInputKey : Int
    , saving : Bool
    , error : Maybe String
    , success : Maybe String
    }


type alias Model =
    { active : Form
    , csrfToken : String
    , baseUrl : String
    , options : FormOptions
    , siteInspection : SiteInspectionModel
    , survey : SurveyModel
    , waterHyacinth : WaterHyacinthForm.Model
    , agentRelease : AgentReleaseForm.Model
    , siteForm : SiteForm.Model
    }


type Msg
    = SelectForm Form
    | SiSiteChanged String
    | SiDateChanged String
    | SiCommentsChanged String
    | SiStatusChanged Int String
    | SiPhotosSelected (List File)
    | SiRemovePhoto Int
    | SaveSiteInspection
    | SiteInspectionResponse (Result String Int)
    | SurveySiteChanged String
    | SurveyDateChanged String
    | SurveyTypeChanged String
    | SurveyDataCapturerChanged String
    | SurveyWeatherChanged String
    | SurveyNotesChanged String
    | AddRow
    | RemoveRow Int
    | RowWeedChanged Int String
    | RowCoverageChanged Int String
    | RowAgentChanged Int String
    | RowNotesChanged Int String
    | ToggleSurveyAgent Int
    | SurveyPhotosSelected (List File)
    | SurveyRemovePhoto Int
    | SaveSurvey
    | SurveyResponse (Result String Int)
    | WaterHyacinthMsg WaterHyacinthForm.Msg
    | AgentReleaseMsg AgentReleaseForm.Msg
    | SiteFormMsg SiteForm.Msg


flagsDecoder : D.Decoder Flags
flagsDecoder =
    D.map4 Flags
        (D.field "csrfToken" D.string)
        (D.field "baseUrl" D.string)
        (D.field "formOptions" Options.decoder)
        (D.oneOf [ D.field "form" D.string, D.succeed "" ])


formFromString : String -> Form
formFromString value =
    case value of
        "survey-weeds-agents" ->
            SurveyWeedsAgents

        "water-hyacinth" ->
            WaterHyacinth

        "agent-release" ->
            AgentRelease

        "site-admin" ->
            SiteAdmin

        _ ->
            SiteInspection


initialRow : List WeedOption -> SurveyRow
initialRow weeds =
    { weedId =
        weeds
            |> List.head
            |> Maybe.map (.id >> String.fromInt)
            |> Maybe.withDefault ""
    , coverage = ""
    , agentId = ""
    , notes = ""
    }


initialStatuses : List WeedOption -> List WeedStatus
initialStatuses weeds =
    List.map
        (\weed -> { weedId = weed.id, name = weed.name, status = "not_recorded" })
        weeds


init : D.Value -> ( Model, Cmd Msg )
init rawFlags =
    case D.decodeValue flagsDecoder rawFlags of
        Ok flags ->
            ( { active = formFromString flags.form
              , csrfToken = flags.csrfToken
              , baseUrl = flags.baseUrl
              , options = flags.formOptions
              , siteInspection =
                    { siteId = ""
                    , inspectedOn = ""
                    , comments = ""
                    , statuses = initialStatuses flags.formOptions.siteInspectionWeeds
                    , photos = []
                    , photoInputKey = 0
                    , saving = False
                    , error = Nothing
                    , success = Nothing
                    }
              , survey =
                    { siteId = ""
                    , surveyedOn = ""
                    , surveyType = ""
                    , dataCapturer = ""
                    , weather = ""
                    , notes = ""
                    , rows = [ initialRow flags.formOptions.weeds ]
                    , surveyAgentIds = []
                    , photos = []
                    , photoInputKey = 0
                    , saving = False
                    , error = Nothing
                    , success = Nothing
                    }
              , waterHyacinth = WaterHyacinthForm.init flags.formOptions flags.csrfToken flags.baseUrl
              , agentRelease = AgentReleaseForm.init flags.formOptions flags.csrfToken flags.baseUrl
              , siteForm = SiteForm.init flags.formOptions flags.csrfToken flags.baseUrl
              }
            , Cmd.none
            )

        Err _ ->
            ( { active = SiteInspection
              , csrfToken = ""
              , baseUrl = ""
              , options = emptyOptions
              , siteInspection = emptySiteInspection
              , survey = emptySurvey
              , waterHyacinth = WaterHyacinthForm.init emptyOptions "" ""
              , agentRelease = AgentReleaseForm.init emptyOptions "" ""
              , siteForm = SiteForm.init emptyOptions "" ""
              }
            , Cmd.none
            )


emptyOptions : FormOptions
emptyOptions =
    { sites = []
    , weeds = []
    , waterHyacinthWeed = Nothing
    , siteInspectionWeeds = []
    , agents = []
    , implementers = []
    , rearingEntities = []
    , plantPhenostages = []
    , leafDamageScales = []
    , surveyTypes = []
    }


emptySiteInspection : SiteInspectionModel
emptySiteInspection =
    { siteId = ""
    , inspectedOn = ""
    , comments = ""
    , statuses = []
    , photos = []
    , photoInputKey = 0
    , saving = False
    , error = Just "Form configuration could not be loaded."
    , success = Nothing
    }


emptySurvey : SurveyModel
emptySurvey =
    { siteId = ""
    , surveyedOn = ""
    , surveyType = ""
    , dataCapturer = ""
    , weather = ""
    , notes = ""
    , rows = []
    , surveyAgentIds = []
    , photos = []
    , photoInputKey = 0
    , saving = False
    , error = Just "Form configuration could not be loaded."
    , success = Nothing
    }


update : Msg -> Model -> ( Model, Cmd Msg )
update msg model =
    case msg of
        SelectForm form ->
            ( { model | active = form }, Cmd.none )

        SiSiteChanged value ->
            ( { model | siteInspection = updateSiteInspection (\form -> { form | siteId = value, error = Nothing }) model.siteInspection }, Cmd.none )

        SiDateChanged value ->
            ( { model | siteInspection = updateSiteInspection (\form -> { form | inspectedOn = value, error = Nothing }) model.siteInspection }, Cmd.none )

        SiCommentsChanged value ->
            ( { model | siteInspection = updateSiteInspection (\form -> { form | comments = value }) model.siteInspection }, Cmd.none )

        SiStatusChanged weedId status ->
            ( { model
                | siteInspection =
                    updateSiteInspection
                        (\form ->
                            { form
                                | statuses =
                                    List.map
                                        (\item ->
                                            if item.weedId == weedId then
                                                { item | status = status }

                                            else
                                                item
                                        )
                                        form.statuses
                            }
                        )
                        model.siteInspection
              }
            , Cmd.none
            )

        SiPhotosSelected files ->
            ( { model
                | siteInspection =
                    updateSiteInspection
                        (\form -> { form | photos = form.photos ++ files })
                        model.siteInspection
              }
            , Cmd.none
            )

        SiRemovePhoto index ->
            ( { model
                | siteInspection =
                    updateSiteInspection
                        (\form -> { form | photos = removeAt index form.photos })
                        model.siteInspection
              }
            , Cmd.none
            )

        SaveSiteInspection ->
            saveSiteInspection model

        SiteInspectionResponse result ->
            case result of
                Ok _ ->
                    ( { model
                        | siteInspection =
                            updateSiteInspection
                                (\form ->
                                    { form
                                        | siteId = ""
                                        , inspectedOn = ""
                                        , comments = ""
                                        , statuses = initialStatuses model.options.siteInspectionWeeds
                                        , photos = []
                                        , photoInputKey = form.photoInputKey + 1
                                        , saving = False
                                        , error = Nothing
                                        , success = Just "Site inspection saved."
                                    }
                                )
                                model.siteInspection
                      }
                    , Cmd.none
                    )

                Err message ->
                    ( { model
                        | siteInspection =
                            updateSiteInspection
                                (\form ->
                                    { form
                                        | saving = False
                                        , error = Just message
                                        , success = Nothing
                                    }
                                )
                                model.siteInspection
                      }
                    , Cmd.none
                    )

        SurveySiteChanged value ->
            ( { model | survey = updateSurvey (\form -> { form | siteId = value, error = Nothing }) model.survey }, Cmd.none )

        SurveyDateChanged value ->
            ( { model | survey = updateSurvey (\form -> { form | surveyedOn = value, error = Nothing }) model.survey }, Cmd.none )

        SurveyTypeChanged value ->
            ( { model | survey = updateSurvey (\form -> { form | surveyType = value }) model.survey }, Cmd.none )

        SurveyDataCapturerChanged value ->
            ( { model | survey = updateSurvey (\form -> { form | dataCapturer = value }) model.survey }, Cmd.none )

        SurveyWeatherChanged value ->
            ( { model | survey = updateSurvey (\form -> { form | weather = value }) model.survey }, Cmd.none )

        SurveyNotesChanged value ->
            ( { model | survey = updateSurvey (\form -> { form | notes = value }) model.survey }, Cmd.none )

        AddRow ->
            ( { model | survey = updateSurvey (\form -> { form | rows = form.rows ++ [ initialRow model.options.weeds ] }) model.survey }, Cmd.none )

        RemoveRow index ->
            ( { model
                | survey =
                    updateSurvey
                        (\form ->
                            { form | rows = removeAt index form.rows }
                        )
                        model.survey
              }
            , Cmd.none
            )

        RowWeedChanged index value ->
            ( { model | survey = updateSurvey (updateRow index (\row -> { row | weedId = value })) model.survey }, Cmd.none )

        RowCoverageChanged index value ->
            ( { model | survey = updateSurvey (updateRow index (\row -> { row | coverage = value })) model.survey }, Cmd.none )

        RowAgentChanged index value ->
            ( { model | survey = updateSurvey (updateRow index (\row -> { row | agentId = value })) model.survey }, Cmd.none )

        RowNotesChanged index value ->
            ( { model | survey = updateSurvey (updateRow index (\row -> { row | notes = value })) model.survey }, Cmd.none )

        ToggleSurveyAgent agentId ->
            ( { model
                | survey =
                    updateSurvey
                        (\form ->
                            { form
                                | surveyAgentIds =
                                    if List.member agentId form.surveyAgentIds then
                                        List.filter (\id -> id /= agentId) form.surveyAgentIds

                                    else
                                        form.surveyAgentIds ++ [ agentId ]
                            }
                        )
                        model.survey
              }
            , Cmd.none
            )

        SurveyPhotosSelected files ->
            ( { model | survey = updateSurvey (\form -> { form | photos = form.photos ++ files }) model.survey }, Cmd.none )

        SurveyRemovePhoto index ->
            ( { model | survey = updateSurvey (\form -> { form | photos = removeAt index form.photos }) model.survey }, Cmd.none )

        SaveSurvey ->
            saveSurvey model

        SurveyResponse result ->
            case result of
                Ok _ ->
                    ( { model
                        | survey =
                            updateSurvey
                                (\form ->
                                    { form
                                        | siteId = ""
                                        , surveyedOn = ""
                                        , surveyType = ""
                                        , dataCapturer = ""
                                        , weather = ""
                                        , notes = ""
                                        , rows = [ initialRow model.options.weeds ]
                                        , surveyAgentIds = []
                                        , photos = []
                                        , photoInputKey = form.photoInputKey + 1
                                        , saving = False
                                        , error = Nothing
                                        , success = Just "Survey saved."
                                    }
                                )
                                model.survey
                      }
                    , Cmd.none
                    )

                Err message ->
                    ( { model
                        | survey =
                            updateSurvey
                                (\form ->
                                    { form
                                        | saving = False
                                        , error = Just message
                                        , success = Nothing
                                    }
                                )
                                model.survey
                      }
                    , Cmd.none
                    )

        WaterHyacinthMsg subMsg ->
            let
                ( form, command ) =
                    WaterHyacinthForm.update model.baseUrl model.csrfToken model.options subMsg model.waterHyacinth
            in
            ( { model | waterHyacinth = form }, Cmd.map WaterHyacinthMsg command )

        AgentReleaseMsg subMsg ->
            let
                ( form, command ) =
                    AgentReleaseForm.update model.baseUrl model.csrfToken model.options subMsg model.agentRelease
            in
            ( { model | agentRelease = form }, Cmd.map AgentReleaseMsg command )

        SiteFormMsg subMsg ->
            let
                ( form, command ) =
                    SiteForm.update model.baseUrl model.csrfToken model.options subMsg model.siteForm
            in
            ( { model | siteForm = form }, Cmd.map SiteFormMsg command )


updateSiteInspection : (SiteInspectionModel -> SiteInspectionModel) -> SiteInspectionModel -> SiteInspectionModel
updateSiteInspection updateFn form =
    updateFn form


updateSurvey : (SurveyModel -> SurveyModel) -> SurveyModel -> SurveyModel
updateSurvey updateFn form =
    updateFn form


updateRow : Int -> (SurveyRow -> SurveyRow) -> SurveyModel -> SurveyModel
updateRow index updateFn form =
    { form
        | rows =
            List.indexedMap
                (\rowIndex row ->
                    if rowIndex == index then
                        updateFn row

                    else
                        row
                )
                form.rows
    }


removeAt : Int -> List a -> List a
removeAt index items =
    items
        |> List.indexedMap Tuple.pair
        |> List.filter (\( rowIndex, _ ) -> rowIndex /= index)
        |> List.map Tuple.second


saveSiteInspection : Model -> ( Model, Cmd Msg )
saveSiteInspection model =
    let
        form =
            model.siteInspection

        observations =
            form.statuses
                |> List.filter (\status -> status.status /= "not_recorded")
                |> List.map
                    (\status ->
                        E.object
                            [ ( "weedId", E.int status.weedId )
                            , ( "status", E.string status.status )
                            ]
                    )
    in
    if form.saving then
        ( model, Cmd.none )

    else if String.isEmpty form.siteId || String.isEmpty form.inspectedOn then
        ( { model
            | siteInspection =
                { form
                    | error = Just "Site and date are required."
                    , success = Nothing
                }
          }
        , Cmd.none
        )

    else
        ( { model
            | siteInspection =
                { form
                    | saving = True
                    , error = Nothing
                    , success = Nothing
                }
          }
        , Http.request
            { method = "POST"
            , url = model.baseUrl ++ "/uploading/site-inspection"
            , body =
                multipartBody
                    (E.object
                        [ ( "siteId", E.int (stringToInt form.siteId) )
                        , ( "inspectedOn", E.string form.inspectedOn )
                        , ( "comments", E.string form.comments )
                        , ( "weeds", E.list identity observations )
                        ]
                    )
                    form.photos
            , headers = [ Http.header "x-csrf-token" model.csrfToken ]
            , expect = Http.expectStringResponse SiteInspectionResponse decodeApiResponse
            , timeout = Nothing
            , tracker = Nothing
            }
        )


saveSurvey : Model -> ( Model, Cmd Msg )
saveSurvey model =
    let
        form =
            model.survey

        validRows =
            List.all (\row -> not (String.isEmpty row.weedId)) form.rows
    in
    if form.saving then
        ( model, Cmd.none )

    else if String.isEmpty form.siteId || String.isEmpty form.surveyedOn then
        ( { model
            | survey =
                { form
                    | error = Just "Site and date are required."
                    , success = Nothing
                }
          }
        , Cmd.none
        )

    else if List.isEmpty form.rows || not validRows then
        ( { model
            | survey =
                { form
                    | error = Just "Add at least one weed row."
                    , success = Nothing
                }
          }
        , Cmd.none
        )

    else
        ( { model
            | survey =
                { form
                    | saving = True
                    , error = Nothing
                    , success = Nothing
                }
          }
        , Http.request
            { method = "POST"
            , url = model.baseUrl ++ "/uploading/survey-weeds-agents"
            , body =
                multipartBody
                    (E.object
                        [ ( "siteId", E.int (stringToInt form.siteId) )
                        , ( "surveyedOn", E.string form.surveyedOn )
                        , ( "surveyType", E.string form.surveyType )
                        , ( "dataCapturer", E.string form.dataCapturer )
                        , ( "weather", E.string form.weather )
                        , ( "notes", E.string form.notes )
                        , ( "rows", E.list encodeRow form.rows )
                        , ( "surveyAgentIds", E.list E.int form.surveyAgentIds )
                        ]
                    )
                    form.photos
            , headers = [ Http.header "x-csrf-token" model.csrfToken ]
            , expect = Http.expectStringResponse SurveyResponse decodeApiResponse
            , timeout = Nothing
            , tracker = Nothing
            }
        )


multipartBody : E.Value -> List File -> Http.Body
multipartBody payload photos =
    let
        textParts =
            [ Http.stringPart "payload" (E.encode 0 payload) ]

        fileParts =
            List.indexedMap
                (\index file -> Http.filePart ("photos[" ++ String.fromInt index ++ "]") file)
                photos
    in
    Http.multipartBody (textParts ++ fileParts)


encodeRow : SurveyRow -> E.Value
encodeRow row =
    E.object
        [ ( "weedId", E.string row.weedId )
        , ( "coverage", E.string row.coverage )
        , ( "agentId", E.string row.agentId )
        , ( "notes", E.string row.notes )
        ]


stringToInt : String -> Int
stringToInt value =
    String.toInt value |> Maybe.withDefault 0


decodeApiResponse : Http.Response String -> Result String Int
decodeApiResponse response =
    case response of
        Http.GoodStatus_ _ body ->
            case D.decodeString (D.field "id" D.string) body of
                Ok id ->
                    Ok (stringToInt id)

                Err _ ->
                    Err "Unexpected server response."

        Http.BadStatus_ _ body ->
            Err (decodeErrorBody body)

        Http.BadUrl_ _ ->
            Err "Invalid form URL."

        Http.Timeout_ ->
            Err "Request timed out. Check whether the record was saved."

        Http.NetworkError_ ->
            Err "Network error. Check whether the record was saved."


decodeErrorBody : String -> String
decodeErrorBody body =
    D.decodeString
        (D.oneOf
            [ D.field "message" D.string
            , D.field "error" D.string
            ]
        )
        body
        |> Result.withDefault "Unable to save the record."


view : Model -> Html Msg
view model =
    div [ class "animate-fade-in" ]
        [ div [ class "uploading-container survey-forms-container" ]
            [ h2 [ class "add-observation" ] [ text "Add CBC Data" ]
            , p [ class "survey-form-intro" ]
                [ text "Choose the form that matches the field data you are entering." ]
            , div [ class "survey-tabs" ]
                [ C.tabButton (model.active == SiteInspection) "Site inspection" (SelectForm SiteInspection)
                , C.tabButton (model.active == SurveyWeedsAgents) "Survey weeds & agents" (SelectForm SurveyWeedsAgents)
                , C.tabButton (model.active == WaterHyacinth) "Water hyacinth" (SelectForm WaterHyacinth)
                , C.tabButton (model.active == AgentRelease) "Agent release" (SelectForm AgentRelease)
                , C.tabButton (model.active == SiteAdmin) "Site administration" (SelectForm SiteAdmin)
                ]
            , case model.active of
                SiteInspection ->
                    viewSiteInspection model

                SurveyWeedsAgents ->
                    viewSurvey model

                WaterHyacinth ->
                    Html.map WaterHyacinthMsg (WaterHyacinthForm.view model.waterHyacinth model.options)

                AgentRelease ->
                    Html.map AgentReleaseMsg (AgentReleaseForm.view model.agentRelease model.options)

                SiteAdmin ->
                    Html.map SiteFormMsg (SiteForm.view model.siteForm model.options)
            ]
        ]


viewSiteInspection : Model -> Html Msg
viewSiteInspection model =
    let
        form =
            model.siteInspection

        siteOptions =
            List.map (\site -> ( String.fromInt site.id, siteLabel site )) model.options.sites
    in
    section []
        [ C.banner "error" form.error
        , C.banner "success" form.success
        , Html.form [ onSubmit SaveSiteInspection ]
            [ C.selectField "Site" True siteOptions form.siteId SiSiteChanged
            , C.field "Inspection date"
                True
                [ input
                    [ type_ "date"
                    , value form.inspectedOn
                    , onInput SiDateChanged
                    ]
                    []
                ]
            , C.textareaField "Comments" False form.comments SiCommentsChanged
            , div [ class "field" ]
                [ Html.label [] [ text "Weed presence / absence" ]
                , if List.isEmpty form.statuses then
                    p [ class "survey-empty-note" ]
                        [ text "No site-inspection weeds are configured." ]

                  else
                    div [ class "survey-status-list" ]
                        (List.map viewWeedStatus form.statuses)
                ]
            , C.fileInput "Photos" form.photoInputKey SiPhotosSelected
            , C.photoList form.photos SiRemovePhoto
            , div [ class "uploading-buttons" ]
                [ C.submitButton form.saving "Save site inspection" "Saving…" ]
            ]
        ]


viewWeedStatus : WeedStatus -> Html Msg
viewWeedStatus status =
    div [ class "survey-status-row" ]
        [ span [ class "survey-status-name" ] [ text status.name ]
        , Html.select [ onInput (SiStatusChanged status.weedId) ]
            [ Html.option [ value "not_recorded", Html.Attributes.selected (status.status == "not_recorded") ] [ text "Not recorded" ]
            , Html.option [ value "present", Html.Attributes.selected (status.status == "present") ] [ text "Present" ]
            , Html.option [ value "absent", Html.Attributes.selected (status.status == "absent") ] [ text "Absent" ]
            ]
        ]


viewSurvey : Model -> Html Msg
viewSurvey model =
    let
        form =
            model.survey

        siteOptions =
            List.map (\site -> ( String.fromInt site.id, siteLabel site )) model.options.sites

        weedOptions =
            List.map (\weed -> ( String.fromInt weed.id, weed.name )) model.options.weeds

        agentOptions =
            List.map (\agent -> ( String.fromInt agent.id, agentLabel agent )) model.options.agents

        surveyTypeOptions =
            List.map (\surveyType -> ( surveyType, surveyType )) model.options.surveyTypes
    in
    section []
        [ C.banner "error" form.error
        , C.banner "success" form.success
        , Html.form [ onSubmit SaveSurvey ]
            [ div [ class "survey-header-grid" ]
                [ C.selectField "Site" True siteOptions form.siteId SurveySiteChanged
                , C.field "Survey date"
                    True
                    [ input [ type_ "date", value form.surveyedOn, onInput SurveyDateChanged ] [] ]
                , C.selectField "Survey type" True surveyTypeOptions form.surveyType SurveyTypeChanged
                , C.textField "Data capturer" False form.dataCapturer "Name" SurveyDataCapturerChanged
                , C.textField "Weather" False form.weather "Weather" SurveyWeatherChanged
                ]
            , C.textareaField "Survey notes" False form.notes SurveyNotesChanged
            , div [ class "field" ]
                [ Html.label [] [ text "Weeds and biocontrol agents" ]
                , div [ class "survey-rows" ]
                    (List.indexedMap (viewSurveyRow weedOptions agentOptions) form.rows)
                , C.addButton "+ Add weed row" AddRow
                ]
            , div [ class "field" ]
                [ Html.label [] [ text "Survey-level control agents" ]
                , div [ class "survey-agent-checks" ]
                    (List.map (viewSurveyAgentCheck form.surveyAgentIds) model.options.agents)
                ]
            , C.fileInput "Photos" form.photoInputKey SurveyPhotosSelected
            , C.photoList form.photos SurveyRemovePhoto
            , div [ class "uploading-buttons" ]
                [ C.submitButton form.saving "Save survey" "Saving…" ]
            ]
        ]


viewSurveyRow : List ( String, String ) -> List ( String, String ) -> Int -> SurveyRow -> Html Msg
viewSurveyRow weedOptions agentOptions index row =
    div [ class "survey-row" ]
        [ C.selectField "Weed" True weedOptions row.weedId (RowWeedChanged index)
        , C.textField "Coverage %" False row.coverage "e.g. 42 or <1" (RowCoverageChanged index)
        , C.selectField "Agent code" False agentOptions row.agentId (RowAgentChanged index)
        , C.textField "Row notes" False row.notes "Optional" (RowNotesChanged index)
        , C.removeButton (RemoveRow index)
        ]


viewSurveyAgentCheck : List Int -> AgentOption -> Html Msg
viewSurveyAgentCheck selected agent =
    C.checkboxField (agentLabel agent) (List.member agent.id selected) (ToggleSurveyAgent agent.id)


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


main : Program D.Value Model Msg
main =
    Browser.element
        { init = init
        , update = update
        , view = view
        , subscriptions = \_ -> Sub.none
        }
