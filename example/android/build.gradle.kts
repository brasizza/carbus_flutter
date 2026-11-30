allprojects {
    repositories {
        google()
        mavenCentral()
        // jconfig-carbus: ./gradlew publishToMavenLocal while the repository is private...
        mavenLocal {
            content { includeGroup("com.github.filpgame.jconfig-carbus") }
        }
        // ...or JitPack once it is public
        maven("https://jitpack.io") {
            content { includeGroupByRegex("com\\.github\\..*") }
        }
    }
}

val newBuildDir: Directory =
    rootProject.layout.buildDirectory
        .dir("../../build")
        .get()
rootProject.layout.buildDirectory.value(newBuildDir)

subprojects {
    val newSubprojectBuildDir: Directory = newBuildDir.dir(project.name)
    project.layout.buildDirectory.value(newSubprojectBuildDir)
}
subprojects {
    project.evaluationDependsOn(":app")
}

tasks.register<Delete>("clean") {
    delete(rootProject.layout.buildDirectory)
}
