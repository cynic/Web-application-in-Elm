module WaterHyacinthForm exposing (Model, Msg, init, update, view)

import File exposing (File)
import Html exposing (Html, div, h3, p, text)
import Html.Attributes exposing (class)
import Html.Events exposing (onSubmit)
import Http
import Json.Encode as E
import SurveyFormComponents as C
import SurveyFormHttp as FormHttp
import SurveyFormOptions as Options exposing (FormOptions)


type alias Model =
    { weedId : String
    , siteId : String
    , surveyedOn : String
    , dataCapturer : String
    , weather : String
    , notes : String
    , whNotes : String
    , siteCover : String
    , matSampleSize : String
    , adultMirids : String
    , approxMirids : String
    , quadrats : List QuadratRow
    , plants : List PlantRow
    , weevils : List WeevilRow
    , moth : List MothRow
    , mites : List MiteRow
    , mirids : List MiridRow
    , pathogens : List PathogenRow
    , photos : List File
    , photoInputKey : Int
    , saving : Bool
    , error : Maybe String
    , success : Maybe String
    }


type alias QuadratRow =
    { quadratNumber : String
    , individualPlants : String
    , aboveLivingBiomass : String
    , belowLivingBiomass : String
    , deadBiomass : String
    }


type alias PlantRow =
    { plantNumber : String
    , phenostageId : String
    , longestPetiole : String
    , leaf2PetioleLength : String
    , leaf2Area : String
    , leaf2Scars : String
    , leaf2Mines : String
    , miteLeaf5Damage : String
    , miridLeaf4Damage : String
    , damageNotes : String
    , maxRootLength : String
    , numRamets : String
    , numFlowers : String
    , numLeaves : String
    }


type alias WeevilRow =
    { agentId : String
    , present : String
    , feedingScars : String
    , larvaeInstar1 : String
    , larvaeInstar2 : String
    , larvaeInstar3 : String
    , petiolesMined : String
    , pupae : String
    , notes : String
    }


type alias MothRow =
    { agentId : String
    , present : String
    , larvae : String
    , pupae : String
    , petiolesMined : String
    , notes : String
    }


type alias MiteRow =
    { agentId : String
    , leafDamageScaleId : String
    , damagePercentage : String
    , damageNotes : String
    }


type alias MiridRow =
    { agentId : String
    , leafDamageScaleId : String
    , nymphs : String
    , damagePercentage : String
    , damageNotes : String
    }


type alias PathogenRow =
    { agentId : String
    , present : String
    , pathogenName : String
    }


type QuadratField
    = QuadratNumber
    | QuadratPlants
    | QuadratAbove
    | QuadratBelow
    | QuadratDead


type PlantField
    = PlantNumber
    | PlantPhenostage
    | PlantLongestPetiole
    | PlantLeaf2Petiole
    | PlantLeaf2Area
    | PlantScars
    | PlantMines
    | PlantMiteDamage
    | PlantMiridDamage
    | PlantDamageNotes
    | PlantMaxRoot
    | PlantRamets
    | PlantFlowers
    | PlantLeaves


type WeevilField
    = WeevilAgent
    | WeevilPresent
    | WeevilScars
    | WeevilLarvae1
    | WeevilLarvae2
    | WeevilLarvae3
    | WeevilPetioles
    | WeevilPupae
    | WeevilNotes


type MothField
    = MothAgent
    | MothPresent
    | MothLarvae
    | MothPupae
    | MothPetioles
    | MothNotes


type MiteField
    = MiteAgent
    | MiteScale
    | MiteDamage
    | MiteNotes


type MiridField
    = MiridAgent
    | MiridScale
    | MiridNymphs
    | MiridDamage
    | MiridNotes


type PathogenField
    = PathogenAgent
    | PathogenPresent
    | PathogenName


type Msg
    = WeedChanged String
    | SiteChanged String
    | DateChanged String
    | DataCapturerChanged String
    | WeatherChanged String
    | NotesChanged String
    | WhNotesChanged String
    | SiteCoverChanged String
    | MatSampleSizeChanged String
    | AdultMiridsChanged String
    | ApproxMiridsChanged String
    | QuadratChanged Int QuadratField String
    | AddQuadrat
    | RemoveQuadrat Int
    | PlantChanged Int PlantField String
    | AddPlant
    | RemovePlant Int
    | WeevilChanged Int WeevilField String
    | AddWeevil
    | RemoveWeevil Int
    | MothChanged Int MothField String
    | AddMoth
    | RemoveMoth Int
    | MiteChanged Int MiteField String
    | AddMite
    | RemoveMite Int
    | MiridChanged Int MiridField String
    | AddMirid
    | RemoveMirid Int
    | PathogenChanged Int PathogenField String
    | AddPathogen
    | RemovePathogen Int
    | PhotosSelected (List File)
    | RemovePhoto Int
    | Save
    | Response (Result String Int)


init : FormOptions -> String -> String -> Model
init options _ _ =
    { weedId =
        options.waterHyacinthWeed
            |> Maybe.map (.id >> String.fromInt)
            |> Maybe.withDefault ""
    , siteId = ""
    , surveyedOn = ""
    , dataCapturer = ""
    , weather = ""
    , notes = ""
    , whNotes = ""
    , siteCover = ""
    , matSampleSize = ""
    , adultMirids = "false"
    , approxMirids = ""
    , quadrats = [ emptyQuadrat 1 ]
    , plants = [ emptyPlant 1 ]
    , weevils = []
    , moth = []
    , mites = []
    , mirids = []
    , pathogens = []
    , photos = []
    , photoInputKey = 0
    , saving = False
    , error = Nothing
    , success = Nothing
    }


emptyQuadrat : Int -> QuadratRow
emptyQuadrat number =
    { quadratNumber = String.fromInt number
    , individualPlants = ""
    , aboveLivingBiomass = ""
    , belowLivingBiomass = ""
    , deadBiomass = ""
    }


emptyPlant : Int -> PlantRow
emptyPlant number =
    { plantNumber = String.fromInt number
    , phenostageId = ""
    , longestPetiole = ""
    , leaf2PetioleLength = ""
    , leaf2Area = ""
    , leaf2Scars = ""
    , leaf2Mines = ""
    , miteLeaf5Damage = ""
    , miridLeaf4Damage = ""
    , damageNotes = ""
    , maxRootLength = ""
    , numRamets = ""
    , numFlowers = ""
    , numLeaves = ""
    }


emptyWeevil : WeevilRow
emptyWeevil =
    { agentId = ""
    , present = "false"
    , feedingScars = ""
    , larvaeInstar1 = ""
    , larvaeInstar2 = ""
    , larvaeInstar3 = ""
    , petiolesMined = ""
    , pupae = "false"
    , notes = ""
    }


emptyMoth : MothRow
emptyMoth =
    { agentId = ""
    , present = "false"
    , larvae = "false"
    , pupae = "false"
    , petiolesMined = ""
    , notes = ""
    }


emptyMite : MiteRow
emptyMite =
    { agentId = ""
    , leafDamageScaleId = ""
    , damagePercentage = ""
    , damageNotes = ""
    }


emptyMirid : MiridRow
emptyMirid =
    { agentId = ""
    , leafDamageScaleId = ""
    , nymphs = "false"
    , damagePercentage = ""
    , damageNotes = ""
    }


emptyPathogen : PathogenRow
emptyPathogen =
    { agentId = ""
    , present = "false"
    , pathogenName = ""
    }


update : String -> String -> FormOptions -> Msg -> Model -> ( Model, Cmd Msg )
update baseUrl csrfToken options msg model =
    case msg of
        WeedChanged value ->
            ( { model | weedId = value }, Cmd.none )

        SiteChanged value ->
            ( { model | siteId = value, error = Nothing }, Cmd.none )

        DateChanged value ->
            ( { model | surveyedOn = value, error = Nothing }, Cmd.none )

        DataCapturerChanged value ->
            ( { model | dataCapturer = value }, Cmd.none )

        WeatherChanged value ->
            ( { model | weather = value }, Cmd.none )

        NotesChanged value ->
            ( { model | notes = value }, Cmd.none )

        WhNotesChanged value ->
            ( { model | whNotes = value }, Cmd.none )

        SiteCoverChanged value ->
            ( { model | siteCover = value }, Cmd.none )

        MatSampleSizeChanged value ->
            ( { model | matSampleSize = value }, Cmd.none )

        AdultMiridsChanged value ->
            ( { model | adultMirids = value }, Cmd.none )

        ApproxMiridsChanged value ->
            ( { model | approxMirids = value }, Cmd.none )

        QuadratChanged index field value ->
            ( { model | quadrats = updateAt index (setQuadrat field value) model.quadrats }, Cmd.none )

        AddQuadrat ->
            ( { model | quadrats = model.quadrats ++ [ emptyQuadrat (List.length model.quadrats + 1) ] }, Cmd.none )

        RemoveQuadrat index ->
            ( { model | quadrats = removeAt index model.quadrats }, Cmd.none )

        PlantChanged index field value ->
            ( { model | plants = updateAt index (setPlant field value) model.plants }, Cmd.none )

        AddPlant ->
            ( { model | plants = model.plants ++ [ emptyPlant (List.length model.plants + 1) ] }, Cmd.none )

        RemovePlant index ->
            ( { model | plants = removeAt index model.plants }, Cmd.none )

        WeevilChanged index field value ->
            ( { model | weevils = updateAt index (setWeevil field value) model.weevils }, Cmd.none )

        AddWeevil ->
            ( { model | weevils = model.weevils ++ [ emptyWeevil ] }, Cmd.none )

        RemoveWeevil index ->
            ( { model | weevils = removeAt index model.weevils }, Cmd.none )

        MothChanged index field value ->
            ( { model | moth = updateAt index (setMoth field value) model.moth }, Cmd.none )

        AddMoth ->
            ( { model | moth = model.moth ++ [ emptyMoth ] }, Cmd.none )

        RemoveMoth index ->
            ( { model | moth = removeAt index model.moth }, Cmd.none )

        MiteChanged index field value ->
            ( { model | mites = updateAt index (setMite field value) model.mites }, Cmd.none )

        AddMite ->
            ( { model | mites = model.mites ++ [ emptyMite ] }, Cmd.none )

        RemoveMite index ->
            ( { model | mites = removeAt index model.mites }, Cmd.none )

        MiridChanged index field value ->
            ( { model | mirids = updateAt index (setMirid field value) model.mirids }, Cmd.none )

        AddMirid ->
            ( { model | mirids = model.mirids ++ [ emptyMirid ] }, Cmd.none )

        RemoveMirid index ->
            ( { model | mirids = removeAt index model.mirids }, Cmd.none )

        PathogenChanged index field value ->
            ( { model | pathogens = updateAt index (setPathogen field value) model.pathogens }, Cmd.none )

        AddPathogen ->
            ( { model | pathogens = model.pathogens ++ [ emptyPathogen ] }, Cmd.none )

        RemovePathogen index ->
            ( { model | pathogens = removeAt index model.pathogens }, Cmd.none )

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
                        , surveyedOn = ""
                        , dataCapturer = ""
                        , weather = ""
                        , notes = ""
                        , whNotes = ""
                        , siteCover = ""
                        , matSampleSize = ""
                        , adultMirids = "false"
                        , approxMirids = ""
                        , quadrats = [ emptyQuadrat 1 ]
                        , plants = [ emptyPlant 1 ]
                        , weevils = []
                        , moth = []
                        , mites = []
                        , mirids = []
                        , pathogens = []
                        , photos = []
                        , photoInputKey = model.photoInputKey + 1
                        , saving = False
                        , error = Nothing
                        , success = Just "Water hyacinth survey saved."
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

    else if String.isEmpty model.siteId || String.isEmpty model.surveyedOn || String.isEmpty model.weedId then
        ( { model | error = Just "Site, date, and water hyacinth weed are required.", success = Nothing }, Cmd.none )

    else
        ( { model | saving = True, error = Nothing, success = Nothing }
        , Http.request
            { method = "POST"
            , url = baseUrl ++ "/uploading/water-hyacinth"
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
                [ ( "weedId", E.string model.weedId )
                , ( "siteId", E.string model.siteId )
                , ( "surveyedOn", E.string model.surveyedOn )
                , ( "dataCapturer", E.string model.dataCapturer )
                , ( "weather", E.string model.weather )
                , ( "notes", E.string model.notes )
                , ( "whNotes", E.string model.whNotes )
                , ( "siteCover", E.string model.siteCover )
                , ( "matSampleSize", E.string model.matSampleSize )
                , ( "adultMirids", E.string model.adultMirids )
                , ( "approxMirids", E.string model.approxMirids )
                , ( "quadrats", E.list encodeQuadrat model.quadrats )
                , ( "plants", E.list encodePlant model.plants )
                , ( "weevils", E.list encodeWeevil model.weevils )
                , ( "moth", E.list encodeMoth model.moth )
                , ( "mites", E.list encodeMite model.mites )
                , ( "mirids", E.list encodeMirid model.mirids )
                , ( "pathogens", E.list encodePathogen model.pathogens )
                ]

        textParts =
            [ Http.stringPart "payload" (E.encode 0 payload) ]

        fileParts =
            List.indexedMap
                (\index file -> Http.filePart ("photos[" ++ String.fromInt index ++ "]") file)
                model.photos
    in
    Http.multipartBody (textParts ++ fileParts)


view : Model -> FormOptions -> Html Msg
view model options =
    let
        siteOptions =
            List.map (\site -> ( String.fromInt site.id, siteLabel site )) options.sites

        weedOptions =
            List.map (\weed -> ( String.fromInt weed.id, weed.name )) options.weeds

        agentOptions =
            List.map (\agent -> ( String.fromInt agent.id, agentLabel agent )) options.agents

        scaleOptions =
            ( "", "None" )
                :: List.map
                    (\scale -> ( String.fromInt scale.id, scale.code ))
                    options.leafDamageScales

        phenostageOptions =
            ( "", "None" )
                :: List.map
                    (\stage -> ( String.fromInt stage.id, stage.code ))
                    options.plantPhenostages

        yesNo =
            [ ( "true", "Yes" ), ( "false", "No" ) ]
    in
    div []
        [ C.banner "error" model.error
        , C.banner "success" model.success
        , Html.form [ onSubmit Save ]
            [ div [ class "survey-header-grid" ]
                [ C.selectField "Site" True siteOptions model.siteId SiteChanged
                , C.dateField "Survey date" True model.surveyedOn DateChanged
                , C.selectField "Weed" True weedOptions model.weedId WeedChanged
                , C.textField "Data capturer" False model.dataCapturer "Name" DataCapturerChanged
                , C.textField "Weather" False model.weather "Weather" WeatherChanged
                ]
            , C.textareaField "Survey notes" False model.notes NotesChanged
            , div [ class "survey-wh-section" ]
                [ h3 [] [ text "Water hyacinth cover" ]
                , div [ class "survey-header-grid" ]
                    [ C.numberField "Site cover %" False model.siteCover "0–100" SiteCoverChanged
                    , C.numberField "Mat sample size" False model.matSampleSize "Size" MatSampleSizeChanged
                    , C.selectField "Adult mirids" False yesNo model.adultMirids AdultMiridsChanged
                    , C.numberField "Approx. mirids" False model.approxMirids "Count" ApproxMiridsChanged
                    ]
                , C.textareaField "WH notes" False model.whNotes WhNotesChanged
                ]
            , div [ class "survey-wh-section" ]
                [ h3 [] [ text "Quadrat biomass" ]
                , div [ class "survey-wh-rows" ]
                    (List.indexedMap viewQuadratRow model.quadrats)
                , C.addButton "+ Add quadrat" AddQuadrat
                ]
            , div [ class "survey-wh-section" ]
                [ h3 [] [ text "Plant measurements" ]
                , div [ class "survey-wh-rows" ]
                    (List.indexedMap (viewPlantRow phenostageOptions) model.plants)
                , C.addButton "+ Add plant" AddPlant
                ]
            , div [ class "survey-wh-section" ]
                [ h3 [] [ text "Weevil observations" ]
                , div [ class "survey-wh-rows" ]
                    (List.indexedMap (viewWeevilRow agentOptions yesNo) model.weevils)
                , C.addButton "+ Add weevil observation" AddWeevil
                ]
            , div [ class "survey-wh-section" ]
                [ h3 [] [ text "Moth observations" ]
                , div [ class "survey-wh-rows" ]
                    (List.indexedMap (viewMothRow agentOptions yesNo) model.moth)
                , C.addButton "+ Add moth observation" AddMoth
                ]
            , div [ class "survey-wh-section" ]
                [ h3 [] [ text "Mite observations" ]
                , div [ class "survey-wh-rows" ]
                    (List.indexedMap (viewMiteRow agentOptions scaleOptions) model.mites)
                , C.addButton "+ Add mite observation" AddMite
                ]
            , div [ class "survey-wh-section" ]
                [ h3 [] [ text "Mirid observations" ]
                , div [ class "survey-wh-rows" ]
                    (List.indexedMap (viewMiridRow agentOptions scaleOptions yesNo) model.mirids)
                , C.addButton "+ Add mirid observation" AddMirid
                ]
            , div [ class "survey-wh-section" ]
                [ h3 [] [ text "Pathogen observations" ]
                , div [ class "survey-wh-rows" ]
                    (List.indexedMap (viewPathogenRow agentOptions yesNo) model.pathogens)
                , C.addButton "+ Add pathogen observation" AddPathogen
                ]
            , C.fileInput "Photos" model.photoInputKey PhotosSelected
            , C.photoList model.photos RemovePhoto
            , div [ class "uploading-buttons" ]
                [ C.submitButton model.saving "Save WH survey" "Saving…" ]
            ]
        ]


viewQuadratRow : Int -> QuadratRow -> Html Msg
viewQuadratRow index row =
    div [ class "survey-wh-row survey-wh-quadrat" ]
        [ C.numberField "Quadrat" False row.quadratNumber "1" (QuadratChanged index QuadratNumber)
        , C.numberField "Plants" False row.individualPlants "Count" (QuadratChanged index QuadratPlants)
        , C.numberField "Above biomass" False row.aboveLivingBiomass "g" (QuadratChanged index QuadratAbove)
        , C.numberField "Below biomass" False row.belowLivingBiomass "g" (QuadratChanged index QuadratBelow)
        , C.numberField "Dead biomass" False row.deadBiomass "g" (QuadratChanged index QuadratDead)
        , C.removeButton (RemoveQuadrat index)
        ]


viewPlantRow : List ( String, String ) -> Int -> PlantRow -> Html Msg
viewPlantRow phenostageOptions index row =
    div [ class "survey-wh-row survey-wh-plant" ]
        [ C.numberField "Plant" False row.plantNumber "1" (PlantChanged index PlantNumber)
        , C.selectField "Phenostage" False phenostageOptions row.phenostageId (PlantChanged index PlantPhenostage)
        , C.numberField "Longest petiole" False row.longestPetiole "mm" (PlantChanged index PlantLongestPetiole)
        , C.numberField "Leaf 2 petiole" False row.leaf2PetioleLength "mm" (PlantChanged index PlantLeaf2Petiole)
        , C.numberField "Leaf 2 area" False row.leaf2Area "cm²" (PlantChanged index PlantLeaf2Area)
        , C.numberField "Leaf 2 scars" False row.leaf2Scars "Count" (PlantChanged index PlantScars)
        , C.numberField "Leaf 2 mines" False row.leaf2Mines "Count" (PlantChanged index PlantMines)
        , C.numberField "Mite damage" False row.miteLeaf5Damage "%" (PlantChanged index PlantMiteDamage)
        , C.numberField "Mirid damage" False row.miridLeaf4Damage "%" (PlantChanged index PlantMiridDamage)
        , C.textField "Damage notes" False row.damageNotes "Raw notes" (PlantChanged index PlantDamageNotes)
        , C.numberField "Max root" False row.maxRootLength "mm" (PlantChanged index PlantMaxRoot)
        , C.numberField "Ramets" False row.numRamets "Count" (PlantChanged index PlantRamets)
        , C.numberField "Flowers" False row.numFlowers "Count" (PlantChanged index PlantFlowers)
        , C.numberField "Leaves" False row.numLeaves "Count" (PlantChanged index PlantLeaves)
        , C.removeButton (RemovePlant index)
        ]


viewWeevilRow : List ( String, String ) -> List ( String, String ) -> Int -> WeevilRow -> Html Msg
viewWeevilRow agentOptions yesNo index row =
    div [ class "survey-wh-row survey-wh-agent" ]
        [ C.selectField "Weevil agent" False agentOptions row.agentId (WeevilChanged index WeevilAgent)
        , C.selectField "Present" False yesNo row.present (WeevilChanged index WeevilPresent)
        , C.numberField "Feeding scars" False row.feedingScars "Count" (WeevilChanged index WeevilScars)
        , C.numberField "Larvae 1" False row.larvaeInstar1 "Count" (WeevilChanged index WeevilLarvae1)
        , C.numberField "Larvae 2" False row.larvaeInstar2 "Count" (WeevilChanged index WeevilLarvae2)
        , C.numberField "Larvae 3" False row.larvaeInstar3 "Count" (WeevilChanged index WeevilLarvae3)
        , C.numberField "Petioles mined" False row.petiolesMined "Count" (WeevilChanged index WeevilPetioles)
        , C.selectField "Pupae" False yesNo row.pupae (WeevilChanged index WeevilPupae)
        , C.textField "Notes" False row.notes "Raw notes" (WeevilChanged index WeevilNotes)
        , C.removeButton (RemoveWeevil index)
        ]


viewMothRow : List ( String, String ) -> List ( String, String ) -> Int -> MothRow -> Html Msg
viewMothRow agentOptions yesNo index row =
    div [ class "survey-wh-row survey-wh-agent" ]
        [ C.selectField "Moth agent" False agentOptions row.agentId (MothChanged index MothAgent)
        , C.selectField "Present" False yesNo row.present (MothChanged index MothPresent)
        , C.selectField "Larvae" False yesNo row.larvae (MothChanged index MothLarvae)
        , C.selectField "Pupae" False yesNo row.pupae (MothChanged index MothPupae)
        , C.numberField "Petioles mined" False row.petiolesMined "Count" (MothChanged index MothPetioles)
        , C.textField "Notes" False row.notes "Raw notes" (MothChanged index MothNotes)
        , C.removeButton (RemoveMoth index)
        ]


viewMiteRow : List ( String, String ) -> List ( String, String ) -> Int -> MiteRow -> Html Msg
viewMiteRow agentOptions scaleOptions index row =
    div [ class "survey-wh-row survey-wh-agent" ]
        [ C.selectField "Mite agent" False agentOptions row.agentId (MiteChanged index MiteAgent)
        , C.selectField "Damage scale" False scaleOptions row.leafDamageScaleId (MiteChanged index MiteScale)
        , C.numberField "Damage %" False row.damagePercentage "%" (MiteChanged index MiteDamage)
        , C.textField "Notes" False row.damageNotes "Raw notes" (MiteChanged index MiteNotes)
        , C.removeButton (RemoveMite index)
        ]


viewMiridRow : List ( String, String ) -> List ( String, String ) -> List ( String, String ) -> Int -> MiridRow -> Html Msg
viewMiridRow agentOptions scaleOptions yesNo index row =
    div [ class "survey-wh-row survey-wh-agent" ]
        [ C.selectField "Mirid agent" False agentOptions row.agentId (MiridChanged index MiridAgent)
        , C.selectField "Damage scale" False scaleOptions row.leafDamageScaleId (MiridChanged index MiridScale)
        , C.selectField "Nymphs" False yesNo row.nymphs (MiridChanged index MiridNymphs)
        , C.numberField "Damage %" False row.damagePercentage "%" (MiridChanged index MiridDamage)
        , C.textField "Notes" False row.damageNotes "Raw notes" (MiridChanged index MiridNotes)
        , C.removeButton (RemoveMirid index)
        ]


viewPathogenRow : List ( String, String ) -> List ( String, String ) -> Int -> PathogenRow -> Html Msg
viewPathogenRow agentOptions yesNo index row =
    div [ class "survey-wh-row survey-wh-agent" ]
        [ C.selectField "Pathogen agent" False agentOptions row.agentId (PathogenChanged index PathogenAgent)
        , C.selectField "Present" False yesNo row.present (PathogenChanged index PathogenPresent)
        , C.textField "Pathogen name" False row.pathogenName "Name" (PathogenChanged index PathogenName)
        , C.removeButton (RemovePathogen index)
        ]


encodeQuadrat : QuadratRow -> E.Value
encodeQuadrat row =
    E.object
        [ ( "quadratNumber", E.string row.quadratNumber )
        , ( "individualPlants", E.string row.individualPlants )
        , ( "aboveLivingBiomass", E.string row.aboveLivingBiomass )
        , ( "belowLivingBiomass", E.string row.belowLivingBiomass )
        , ( "deadBiomass", E.string row.deadBiomass )
        ]


encodePlant : PlantRow -> E.Value
encodePlant row =
    E.object
        [ ( "plantNumber", E.string row.plantNumber )
        , ( "phenostageId", E.string row.phenostageId )
        , ( "longestPetiole", E.string row.longestPetiole )
        , ( "leaf2PetioleLength", E.string row.leaf2PetioleLength )
        , ( "leaf2Area", E.string row.leaf2Area )
        , ( "leaf2Scars", E.string row.leaf2Scars )
        , ( "leaf2Mines", E.string row.leaf2Mines )
        , ( "miteLeaf5Damage", E.string row.miteLeaf5Damage )
        , ( "miridLeaf4Damage", E.string row.miridLeaf4Damage )
        , ( "damageNotes", E.string row.damageNotes )
        , ( "maxRootLength", E.string row.maxRootLength )
        , ( "numRamets", E.string row.numRamets )
        , ( "numFlowers", E.string row.numFlowers )
        , ( "numLeaves", E.string row.numLeaves )
        ]


encodeWeevil : WeevilRow -> E.Value
encodeWeevil row =
    E.object
        [ ( "agentId", E.string row.agentId )
        , ( "present", E.string row.present )
        , ( "feedingScars", E.string row.feedingScars )
        , ( "larvaeInstar1", E.string row.larvaeInstar1 )
        , ( "larvaeInstar2", E.string row.larvaeInstar2 )
        , ( "larvaeInstar3", E.string row.larvaeInstar3 )
        , ( "petiolesMined", E.string row.petiolesMined )
        , ( "pupae", E.string row.pupae )
        , ( "notes", E.string row.notes )
        ]


encodeMoth : MothRow -> E.Value
encodeMoth row =
    E.object
        [ ( "agentId", E.string row.agentId )
        , ( "present", E.string row.present )
        , ( "larvae", E.string row.larvae )
        , ( "pupae", E.string row.pupae )
        , ( "petiolesMined", E.string row.petiolesMined )
        , ( "notes", E.string row.notes )
        ]


encodeMite : MiteRow -> E.Value
encodeMite row =
    E.object
        [ ( "agentId", E.string row.agentId )
        , ( "leafDamageScaleId", E.string row.leafDamageScaleId )
        , ( "damagePercentage", E.string row.damagePercentage )
        , ( "damageNotes", E.string row.damageNotes )
        ]


encodeMirid : MiridRow -> E.Value
encodeMirid row =
    E.object
        [ ( "agentId", E.string row.agentId )
        , ( "leafDamageScaleId", E.string row.leafDamageScaleId )
        , ( "nymphs", E.string row.nymphs )
        , ( "damagePercentage", E.string row.damagePercentage )
        , ( "damageNotes", E.string row.damageNotes )
        ]


encodePathogen : PathogenRow -> E.Value
encodePathogen row =
    E.object
        [ ( "agentId", E.string row.agentId )
        , ( "present", E.string row.present )
        , ( "pathogenName", E.string row.pathogenName )
        ]


setQuadrat : QuadratField -> String -> QuadratRow -> QuadratRow
setQuadrat field value row =
    case field of
        QuadratNumber ->
            { row | quadratNumber = value }

        QuadratPlants ->
            { row | individualPlants = value }

        QuadratAbove ->
            { row | aboveLivingBiomass = value }

        QuadratBelow ->
            { row | belowLivingBiomass = value }

        QuadratDead ->
            { row | deadBiomass = value }


setPlant : PlantField -> String -> PlantRow -> PlantRow
setPlant field value row =
    case field of
        PlantNumber ->
            { row | plantNumber = value }

        PlantPhenostage ->
            { row | phenostageId = value }

        PlantLongestPetiole ->
            { row | longestPetiole = value }

        PlantLeaf2Petiole ->
            { row | leaf2PetioleLength = value }

        PlantLeaf2Area ->
            { row | leaf2Area = value }

        PlantScars ->
            { row | leaf2Scars = value }

        PlantMines ->
            { row | leaf2Mines = value }

        PlantMiteDamage ->
            { row | miteLeaf5Damage = value }

        PlantMiridDamage ->
            { row | miridLeaf4Damage = value }

        PlantDamageNotes ->
            { row | damageNotes = value }

        PlantMaxRoot ->
            { row | maxRootLength = value }

        PlantRamets ->
            { row | numRamets = value }

        PlantFlowers ->
            { row | numFlowers = value }

        PlantLeaves ->
            { row | numLeaves = value }


setWeevil : WeevilField -> String -> WeevilRow -> WeevilRow
setWeevil field value row =
    case field of
        WeevilAgent ->
            { row | agentId = value }

        WeevilPresent ->
            { row | present = value }

        WeevilScars ->
            { row | feedingScars = value }

        WeevilLarvae1 ->
            { row | larvaeInstar1 = value }

        WeevilLarvae2 ->
            { row | larvaeInstar2 = value }

        WeevilLarvae3 ->
            { row | larvaeInstar3 = value }

        WeevilPetioles ->
            { row | petiolesMined = value }

        WeevilPupae ->
            { row | pupae = value }

        WeevilNotes ->
            { row | notes = value }


setMoth : MothField -> String -> MothRow -> MothRow
setMoth field value row =
    case field of
        MothAgent ->
            { row | agentId = value }

        MothPresent ->
            { row | present = value }

        MothLarvae ->
            { row | larvae = value }

        MothPupae ->
            { row | pupae = value }

        MothPetioles ->
            { row | petiolesMined = value }

        MothNotes ->
            { row | notes = value }


setMite : MiteField -> String -> MiteRow -> MiteRow
setMite field value row =
    case field of
        MiteAgent ->
            { row | agentId = value }

        MiteScale ->
            { row | leafDamageScaleId = value }

        MiteDamage ->
            { row | damagePercentage = value }

        MiteNotes ->
            { row | damageNotes = value }


setMirid : MiridField -> String -> MiridRow -> MiridRow
setMirid field value row =
    case field of
        MiridAgent ->
            { row | agentId = value }

        MiridScale ->
            { row | leafDamageScaleId = value }

        MiridNymphs ->
            { row | nymphs = value }

        MiridDamage ->
            { row | damagePercentage = value }

        MiridNotes ->
            { row | damageNotes = value }


setPathogen : PathogenField -> String -> PathogenRow -> PathogenRow
setPathogen field value row =
    case field of
        PathogenAgent ->
            { row | agentId = value }

        PathogenPresent ->
            { row | present = value }

        PathogenName ->
            { row | pathogenName = value }


updateAt : Int -> (a -> a) -> List a -> List a
updateAt index updateFn items =
    List.indexedMap
        (\rowIndex row ->
            if rowIndex == index then
                updateFn row

            else
                row
        )
        items


removeAt : Int -> List a -> List a
removeAt index items =
    items
        |> List.indexedMap Tuple.pair
        |> List.filter (\( rowIndex, _ ) -> rowIndex /= index)
        |> List.map Tuple.second


siteLabel : Options.SiteOption -> String
siteLabel site =
    case site.location of
        Just location ->
            site.name ++ " — " ++ location

        Nothing ->
            site.name


agentLabel : Options.AgentOption -> String
agentLabel agent =
    case agent.code of
        Just code ->
            code ++ " — " ++ agent.name

        Nothing ->
            agent.name
