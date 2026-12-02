import QtQuick
import "."

// A search field: a text field with the magnifier and a clear button.
//     MacSearchField { placeholderText: "Search"; onTextChanged: backend.searchQuery = text }
MacTextField {
    icon: "search"
    clearButton: true
    placeholderText: qsTr("Search")
}
