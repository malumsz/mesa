import Foundation

enum MockData {

    static let categories: [RecipeCategory] = [
        RecipeCategory(name: "See All"),
        RecipeCategory(name: "Japanese"),
        RecipeCategory(name: "Meat"),
        RecipeCategory(name: "Rice"),
        RecipeCategory(name: "Eggs"),
        RecipeCategory(name: "Spicy"),
        RecipeCategory(name: "Breakfast")
    ]

    static let recipes: [Recipe] = [
        Recipe(
            title: "Teriyaki Chicken",
            summary: "Popular Japanese-inspired dish featuring grilled, broiled, or pan-fried chicken coated in a thick, glossy, sweet-and-savory glaze",
            imageName: "recipe_teriyaki_chicken",
            tags: ["Japanese", "Meat"],
            prepTimeMinutes: 30,
            servings: 1,
            isFavorite: true,
            ingredients: [
                Ingredient(amount: "200 g", name: "Chicken Meat"),
                Ingredient(amount: "20 g", name: "Soy Sauce"),
                Ingredient(amount: "2 tsp", name: "Honey"),
                Ingredient(amount: "30 g", name: "Ketchup"),
                Ingredient(amount: "2 tsp", name: "Worcestershire sauce"),
                Ingredient(amount: "1", name: "Egg")
            ],
            instructions: [
                InstructionStep(number: 1, text: "Heat oil in a large non-stick skillet or wok."),
                InstructionStep(number: 2, text: "Add chicken and let cook (giving space between pieces) until slightly browned on bottom then flip chicken pieces over and cook through.")
            ]
        ),
        Recipe(
            title: "Unstuffed Peppers",
            summary: "This Unstuffed Peppers recipe is a delicious skillet dinner with ground beef, rice, diced tomatoes, and melted cheese.",
            imageName: "recipe_unstuffed_peppers",
            tags: ["Spicy", "Rice"],
            prepTimeMinutes: 60,
            servings: 2
        ),
        Recipe(
            title: "Poached Eggs",
            summary: "A poached egg is an egg that has been cooked outside the shell by poaching. This method of preparation results in a delicate, tender egg.",
            imageName: "recipe_poached_eggs",
            tags: ["Eggs", "Breakfast"],
            prepTimeMinutes: 30,
            servings: 1,
            isFavorite: true
        ),
        Recipe(
            title: "Pizza",
            summary: "Popular Japanese-inspired dish featuring grilled, broiled, and pan-fried in a thick...",
            imageName: "recipe_pizza",
            tags: ["Italian", "Cheese"],
            prepTimeMinutes: 30,
            servings: 1
        )
    ]
}
