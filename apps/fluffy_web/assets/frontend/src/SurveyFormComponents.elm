module SurveyFormComponents exposing
    ( addButton
    , banner
    , field
    , removeButton
    , selectField
    , submitButton
    , tabButton
    , textField
    , textareaField
    )

import Html exposing (Html, button, div, label, option, select, span, text, textarea)
import Html.Attributes exposing (class, disabled, selected, type_, value)
import Html.Events exposing (onClick, onInput)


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
