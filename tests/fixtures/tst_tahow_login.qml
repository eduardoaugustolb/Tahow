import QtQuick
import QtTest
import "../../integrations/ryostore/lockscreen/content" as Tahow

Item {
    width: 900
    height: 600

    QtObject {
        id: sddm
        property int attempts: 0
        property string account: ""
        property int session: -1
        signal loginFailed()
        signal loginSucceeded()
        function login(user, password, index) {
            account = user
            session = index
            attempts++
            loginFailed()
        }
    }
    ListModel {
        id: userModel
        property string lastUser: ""
        property int lastIndex: 0
        ListElement { name: "desktop"; realName: "Desktop"; icon: "" }
    }
    QtObject {
        id: sessionModel
        property int lastIndex: 2
    }
    QtObject {
        id: config
        property string loginUser: "fallback"
        property string background: ""
        property string clock24h: "true"
    }
    Tahow.Main {
        id: theme
        anchors.fill: parent
    }
    TestCase {
        name: "TahowLogin"
        when: windowShown

        function test_submitAndRetry() {
            const input = findChild(theme, "passwordInput")
            tryCompare(input, "activeFocus", true)
            keyClick(Qt.Key_A)
            keyClick(Qt.Key_Return)
            compare(sddm.attempts, 1)
            compare(sddm.account, "desktop")
            compare(sddm.session, 2)
            compare(input.length, 0)
            tryCompare(input, "activeFocus", true)

            userModel.clear()
            tryCompare(theme, "loginUser", "fallback")
            keyClick(Qt.Key_B)
            keyClick(Qt.Key_Enter)
            compare(sddm.attempts, 2)
            compare(sddm.account, "fallback")
        }
    }
}
