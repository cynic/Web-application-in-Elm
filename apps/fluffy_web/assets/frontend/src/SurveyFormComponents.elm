module SurveyFormComponents exposing
    ( addButton
    , banner
    , checkboxField
    , dateField
    , field
    , fileInput
    , numberField
    , photoList
    , removeButton
    , selectField
    , submitButton
    , tabButton
    , textField
    , textareaField
    )

import File exposing (File)
import Html exposing (Html, button, div, input, label, option, select, span, text, textarea)
import Html.Attributes exposing (accept, checked, class, disabled, multiple, selected, type_, value)
import Html.Events exposing (on, onClick, onInput)
import Html.Keyed
import Json.Decode as D


field : String -> Bool -> List (Html msg) -> Html msg
field labelText required children =
    div [ class "field" ]
        (label []
            [ text labelText
            , if required then
                span [ class "required-asterisk" ] [ text "*" ]

              else
                text ""
            ]
            :: children
        )


textField : String -> Bool -> String -> String -> (String -> msg) -> Html msg
textField labelText required currentValue placeholderText onInputMsg =
    field labelText
        required
        [ Html.input
            [ type_ "text"
            , value currentValue
            , Html.Attributes.placeholder placeholderText
            , onInput onInputMsg
            ]
            []
        ]


selectField : String -> Bool -> List ( String, String ) -> String -> (String -> msg) -> Html msg
selectField labelText required options currentValue onInputMsg =
    field labelText
        required
        [ select [ onInput onInputMsg ]
            (option [ value "", selected (currentValue == "") ] [ text "Select…" ]
                :: List.map
                    (\( optionValue, optionLabel ) ->
                        option
                            [ value optionValue
                            , selected (currentValue == optionValue)
                            ]
                            [ text optionLabel ]
                    )
                    options
            )
        ]


textareaField : String -> Bool -> String -> (String -> msg) -> Html msg
textareaField labelText required currentValue onInputMsg =
    field labelText
        required
        [ textarea [ value currentValue, onInput onInputMsg ] [] ]


dateField : String -> Bool -> String -> (String -> msg) -> Html msg
dateField labelText required currentValue onInputMsg =
    field labelText
        required
        [ input [ type_ "date", value currentValue, onInput onInputMsg ] [] ]


numberField : String -> Bool -> String -> String -> (String -> msg) -> Html msg
numberField labelText required currentValue placeholderText onInputMsg =
    field labelText
        required
        [ input
            [ type_ "number"
            , value currentValue
            , Html.Attributes.placeholder placeholderText
            , onInput onInputMsg
            ]
            []
        ]


checkboxField : String -> Bool -> msg -> Html msg
checkboxField labelText isChecked onCheckMsg =
    label [ class "survey-checkbox" ]
        [ input
            [ type_ "checkbox"
            , checked isChecked
            , onClick onCheckMsg
            ]
            []
        , text labelText
        ]


fileInput : String -> Int -> (List File -> msg) -> Html msg
fileInput labelText inputKey onFilesSelected =
    field labelText
        False
        [ Html.Keyed.node "div"
            []
            [ ( String.fromInt inputKey
              , input
                    [ type_ "file"
                    , class "survey-file-input"
                    , accept "image/*"
                    , multiple True
                    , on "change" (D.map onFilesSelected filesDecoder)
                    ]
                    []
              )
            ]
        ]


photoList : List File -> (Int -> msg) -> Html msg
photoList photos onRemove =
    if List.isEmpty photos then
        text ""

    else
        div [ class "survey-photo-list" ]
            (List.indexedMap
                (\index file ->
                    div [ class "survey-photo-item" ]
                        [ text (File.name file)
                        , button
                            [ type_ "button"
                            , class "survey-remove-row"
                            , onClick (onRemove index)
                            ]
                            [ text "Remove" ]
                        ]
                )
                photos
            )


filesDecoder : D.Decoder (List File)
filesDecoder =
    D.at [ "target", "files" ] (D.list File.decoder)


banner : String -> Maybe String -> Html msg
banner kind message =
    case message of
        Just textValue ->
            div [ class ("uploading-message uploading-message-" ++ kind) ]
                [ text textValue ]

        Nothing ->
            text ""


tabButton : Bool -> String -> msg -> Html msg
tabButton active labelText onClickMsg =
    button
        [ type_ "button"
        , class
            (if active then
                "survey-tab survey-tab-active"

             else
                "survey-tab"
            )
        , onClick onClickMsg
        ]
        [ text labelText ]


submitButton : Bool -> String -> String -> Html msg
submitButton saving labelText savingLabel =
    button
        [ type_ "submit"
        , class "save-observation-btn"
        , disabled saving
        ]
        [ text
            (if saving then
                savingLabel

             else
                labelText
            )
        ]


addButton : String -> msg -> Html msg
addButton labelText onClickMsg =
    button
        [ type_ "button"
        , class "survey-add-row"
        , onClick onClickMsg
        ]
        [ text labelText ]


removeButton : msg -> Html msg
removeButton onClickMsg =
    button
        [ type_ "button"
        , class "survey-remove-row"
        , onClick onClickMsg
        ]
        [ text "Remove" ]
